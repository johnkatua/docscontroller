output "docker_compose_env_snippet" {
  sensitive = true
  value     = <<-EOT
    R2_ACCOUNT_ID=${var.account_id}
    R2_BUCKET_NAME=${cloudflare_r2_bucket.pdfs.name}
    WEBHOOK_SECRET=${random_password.webhook_secret.result}
  EOT
}
