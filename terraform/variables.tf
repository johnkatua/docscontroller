variable "cloudflare_api_token" {
  type        = string
  sensitive   = true
  description = "API Token with R2, Queues, Workers, Tunnel, Access, and DNS Edit permissions"
}

variable "account_id" {
  type        = string
  description = "Cloudflare Account ID"
}

variable "ui_origin" {
  type        = string
  default     = "http://localhost:3000"
  description = "SvelteKit origin allowed to render presigned R2 PDFs in iframes"
}
