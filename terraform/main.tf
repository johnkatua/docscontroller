resource "random_password" "webhook_secret" {
  length  = 48
  special = false
}

# 1. R2 Bucket & CORS (for SvelteKit inline PDF upload & preview)
resource "cloudflare_r2_bucket" "pdfs" {
  account_id    = var.account_id
  name          = "docscontroller-pdfs"
  storage_class = "Standard"
}

resource "cloudflare_r2_bucket_cors" "pdfs_cors" {
  account_id  = var.account_id
  bucket_name = cloudflare_r2_bucket.pdfs.name

  rules = [
    {
      id = "AllowDocsControllerUI"
      allowed = {
        methods = ["GET", "HEAD", "PUT"]
        origins = [var.ui_origin]
        headers = ["*"]
      }
      expose_headers  = ["Content-Length", "Content-Type", "ETag"]
      max_age_seconds = 3600
    }
  ]
}

# 2. Queues (Main + DLQ) & R2 Event Notification
resource "cloudflare_queue" "dlq" {
  account_id = var.account_id
  queue_name = "docscontroller-r2-dlq"
}

resource "cloudflare_queue" "events" {
  account_id = var.account_id
  queue_name = "docscontroller-r2-events"
}

resource "cloudflare_r2_bucket_event_notification" "pdf_events" {
  account_id  = var.account_id
  bucket_name = cloudflare_r2_bucket.pdfs.name
  queue_id    = cloudflare_queue.events.id

  rules = [
    {
      description = "Trigger DocsController indexing on PDF upload or deletion"
      actions     = ["PutObject", "CopyObject", "CompleteMultipartUpload", "DeleteObject"]
      suffix      = ".pdf"
    }
  ]
}

# 3. Queue Consumer Worker Script & Binding
resource "cloudflare_workers_script" "consumer_worker" {
  account_id         = var.account_id
  script_name        = "docscontroller-r2-consumer"
  main_module        = "worker.js"
  content_file       = "${path.module}/../worker/worker.js"
  content_sha256     = filesha256("${path.module}/../worker/worker.js")
  compatibility_date = "2026-01-01"

  bindings = [
    {
      name = "WEBHOOK_SECRET"
      type = "secret_text"
      text = random_password.webhook_secret.result
    },
    {
      # Updated automatically when your local Quick Tunnel starts (or via wrangler secret put)
      name = "FASTAPI_PUBLIC_URL"
      type = "secret_text"
      text = "https://trycloudflare.com"
    }
  ]

  lifecycle {
    # Prevent Terraform from overwriting the live Quick Tunnel URL updated by your local host
    ignore_changes = [bindings]
  }
}

resource "cloudflare_queue_consumer" "r2_consumer" {
  account_id        = var.account_id
  queue_id          = cloudflare_queue.events.id
  script_name       = cloudflare_workers_script.consumer_worker.script_name
  type              = "worker"
  dead_letter_queue = cloudflare_queue.dlq.queue_name

  settings = {
    batch_size       = 5
    max_wait_time_ms = 10000
    max_retries      = 3
    retry_delay      = 60
    max_concurrency  = 1
  }
}
