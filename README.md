# DocsController

**DocsController** is a low-memory, self-hosted document indexing, natural-language BM25 search, and cited RAG system built for professionals who create, organize, review or store large volumes of digital paperwork, including records managers, paralegals, auditors, and administrative assistants.

## Architecture

1. **Storage & Direct Upload (Cloudflare R2):** PDFs are uploaded directly from the browser via presigned `PUT` URLs (`docscontroller-pdfs`).
2. **Event-Driven Ingestion (Cloudflare Queues + Worker + DLQ):** R2 object-create/delete notifications push to `docscontroller-r2-events` (with `docscontroller-r2-dlq` for offline recovery) and invoke a Cloudflare Worker protected by a Zero Trust Service Token.
3. **Encrypted Tunnel (`cloudflared`):** Routes webhook payloads from Cloudflare's edge into the local Docker network without opening router ports.
4. **Extraction & Sparse Indexing (Haystack + Docker Model Runner + Qdrant):**
   - Streams PDFs via `boto3` (`io.BytesIO`) with automatic `pytesseract` OCR fallback for scanned pages.
   - Extracts strict Pydantic-enforced metadata using local Qwen via Docker Model Runner.
   - Indexes 300-word passages into disk-backed **Qdrant** using `Qdrant/bm25` sparse vectors.
5. **Search & Inline Preview (FastAPI + SvelteKit):** Translates plain-English legal queries into structured BM25 filters, synthesizes inline-cited summaries, and renders deduplicated source PDFs in a split-pane viewer.

## Quick Start

### 1. Enable Docker Model Runner (Host)
```bash
docker desktop enable model-runner --tcp 12434
docker model pull ai/qwen2.5
```

### 2. Provision Cloudflare Infrastructure

Terraform state lives in the R2 bucket `docscontroller-tfstate` via the S3 backend. One-time setup:

1. Create the state bucket (Terraform can't create its own state bucket):
   `wrangler r2 bucket create docscontroller-tfstate`
2. Create an R2 API token (Dashboard → R2 → Manage R2 API Tokens) with Object Read & Write on that bucket.

Then export the backend credentials and endpoint before running `terraform init`:

```bash
export AWS_ACCESS_KEY_ID="<R2 access key id>"
export AWS_SECRET_ACCESS_KEY="<R2 secret access key>"
export AWS_ENDPOINT_URL_S3="https://<CLOUDFLARE_ACCOUNT_ID>.r2.cloudflarestorage.com"
```

```bash
cd terraform
terraform init
terraform apply \
  -var="cloudflare_api_token=YOUR_TOKEN" \
  -var="account_id=YOUR_ACCOUNT_ID"

# Export generated tunnel & webhook secrets to .env
terraform output -raw docker_compose_env_snippet > ../.env
```

Add your R2 S3 API credentials (`R2_ACCESS_KEY_ID` and `R2_SECRET_ACCESS_KEY`) to `.env`.

### 3. Start Local Containers
```bash
docker compose up --build -d
```

- **SvelteKit UI:** `http://localhost:3000`
- **FastAPI Docs:** `http://localhost:8000/docs`

---

## API Endpoints

| Method | Path | Description |
| :--- | :--- | :--- |
| `GET` | `/health` | Returns indexed PDF count and Qdrant chunk count |
| `POST` | `/upload-url` | Generates a 15-minute presigned R2 `PUT` URL for `.pdf` uploads |
| `POST` | `/index` | Incremental `ETag`-based sync of all PDFs in R2 (`?force_rebuild=true` resets collection) |
| `POST` | `/search` | Structured BM25 search with explicit metadata filters |
| `POST` | `/ask` | Natural-language self-querying, cited Qwen RAG summary, and deduplicated PDF results |
| `POST` | `/webhook/r2` | Zero Trust-protected endpoint triggered by the R2 Queue Consumer Worker |