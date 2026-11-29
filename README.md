# HelpFlow

HelpFlow is an AI-assisted customer support triage, retrieval-augmented generation (RAG), ticket routing, and human-in-the-loop review system built around **n8n**, **PostgreSQL (`pgvector`)**, a **26-article Markdown knowledge base** (for the fictional **OrbitDesk** workspace platform), and a **React + TypeScript + Vite** demo UI (`demo-web`).

> **Portfolio / Demo Notice:** HelpFlow uses synthetic workflows and fictional **OrbitDesk** support documentation. Do not submit real customer data, secrets, passwords, or payment details.

---

## Core Workflows & Scripts (Heart of the Project)

### 1. Workflows (`WF-00` through `WF-06`)

Source workflow templates live in `workflows/`, and templated deployment exports are generated into `deploy/workflows/` via `./scripts/export-workflows.sh`.

- **`WF-00 | KB Ingest and Reindex Articles` (`workflows/00-kb-ingest.json` / `deploy/workflows/00-kb-ingest.json`):**
  - **Trigger:** Protected `POST` webhook at `/webhook/helpflow/kb-ingest` using header authentication (`x-helpflow-admin-token` / `HelpFlow Admin Token`).
  - **Run & Pending Detection:** Upserts an execution record in `helpflow.kb_ingest_runs` (`run_id = $execution.id`, `status = 'running'`), deletes existing chunks in `public.helpflow_kb_chunks` for documents present in `helpflow.kb_ingest_pending`, queries `helpflow.kb_ingest_pending`, and normalizes items via a `Code` node (`has_pending: true/false`).
  - **Chunking, Embedding & Vector Insert:** When pending articles exist (`Has pending?` true branch), `Chunk article` splits each article `body` into `1200`-character chunks with `200`-character overlap (`chunk_index`, `document_id`, `title`, `category`, `source_url`, `version`, `content_hash`, `text`). `Embed native Cloudflare` calls `@cf/baai/bge-small-en-v1.5` (batched at size `5`, `200ms` interval) with `HelpFlow Cloudflare Bearer`, `Aggregate rows` pairs each chunk with `result.data[0]`, and `Insert chunk vector` inserts rows into `public.helpflow_kb_chunks`.
  - **Finalization:** Both branches converge on `Finalize run`, which calls `SELECT helpflow.kb_finalize_ingest($1)` (`$execution.id`) to deactivate removed docs, prune stale chunks, upsert active docs in `helpflow.kb_documents`, mark indexed `last_indexed_at`, update run metrics (`documents_staged`, `documents_pending`, `documents_active`, `documents_indexed`, `chunks_total`), and return JSON via `Respond to Webhook`.
- **`WF-01` – `WF-06` (Referenced by scripts and `demo-web`):**
  - `WF-01 | Chat Intake and Ticket Triage` (`workflows/01-chat-intake-triage.json`) — handles chat intake (`/webhook/a1b2c3d4-e5f6-4789-9abc-def012345678/chat`), triage, and routing (`auto_answer` vs. `human_review`).
  - `WF-02 | Retrieve and Draft Answer` (`workflows/02-retrieve-draft-answer.json`) — retrieves KB chunks and drafts grounded answers.
  - `WF-03 | Escalate and Request Review` (`workflows/03-escalation-review.json`) — handles escalations and human review decisions.
  - `WF-04 | Feedback and Resolution` (`workflows/04-feedback-resolution.json`) — records user feedback and ticket resolution state.
  - `WF-05 | Errors, Retries, and Health` (`workflows/05-errors-health.json`) — exposes `/webhook/helpflow/health` and logs operational errors to `helpflow.ops_error_log`.
  - `WF-06 | Demo Read` (`workflows/06-demo-read.json`) — supports demo state reads for the web frontend.

### 2. Scripts & Database Layer

#### Repository Scripts (`scripts/`)
- **`scripts/generate-env.sh`:** Checks for `openssl`, refuses to overwrite an existing `.env`, copies `.env.example` with `umask 077` and `chmod 600`, generates random hex secrets (`POSTGRES_PASSWORD`, `N8N_ENCRYPTION_KEY`, `RENDER_N8N_ENCRYPTION_KEY`, `HELPFLOW_ADMIN_TOKEN`, `HELPFLOW_REVIEWER_TOKEN`), and prompts you to fill in provider/Neon keys.
- **`scripts/demo-local.sh`:** Loads `.env`, validates Compose config (`docker compose config --quiet`), runs `docker compose up -d --wait`, and prints the local n8n URL and chat webhook URL.
- **`scripts/db-apply.sh`:** Verifies the `postgres` Docker Compose service is running, applies `database/schema.sql` with `ON_ERROR_STOP=1`, and prints tables in the `helpflow` schema plus column definitions for `public.helpflow_kb_chunks`.
- **`scripts/kb-validate.py`:** Scans `knowledge-base/**/*.md` (excluding `README.md`, `README.kb.md`, `index.md`), validates YAML front-matter (`id`, `title`, `version`, `status`, `category`, `last_reviewed`, `source_url`), enforces kebab-case IDs matching filenames, checks allowed statuses/categories and `YYYY-MM-DD` dates, requires `source_url` to start with `http(s)://` and avoid `example.invalid`, verifies H1 matches `title`, enforces `MIN_BODY_CHARS = 200` and `MIN_ACTIVE_ARTICLES = 20`, computes SHA-256 hashes, and writes `knowledge-base/index.json`.
- **`scripts/kb-stage.py`:** Reads `knowledge-base/index.json` and each article's front-matter/body, computes the SHA-256 `content_hash`, writes `.tmp/kb_stage.csv`, truncates `helpflow.kb_ingest_staging`, loads via `\copy ... FROM STDIN WITH (FORMAT csv, HEADER true)`, and verifies the staged row count. Accepts `--neon` (requiring a non-pooler `NEON_DATABASE_URL_DIRECT` in `.env`); otherwise targets local Docker `postgres`.
- **`scripts/kb-ingest-run.sh`:** Runs `python3 scripts/kb-validate.py`, stages articles via `scripts/kb-stage.py` (or `scripts/kb-stage.py --neon` when passed `--neon`), `POST`s `{}` with `x-helpflow-admin-token` to `/webhook/helpflow/kb-ingest` (local `http://127.0.0.1:${N8N_PORT:-5678}` or `${PUBLIC_BASE_URL%/}`), saves `.tmp/kb-ingest-response.json`, and asserts `status == "succeeded"` and required summary fields.
- **`scripts/n8n-import.sh`:** Supports `--base-only`, `--chat-only`, or default (`all`). Generates `.tmp/helpflow-credentials.json` (`helpflow-postgres`, `helpflow-cloudflare-embeddings`, `helpflow-cloudflare-bearer`, `helpflow-admin-token`, plus `helpflow-groq`, `helpflow-openrouter`, and `helpflow-reviewer-token` when `MODE != "base"`). Substitutes model and Cloudflare account placeholders in `workflows/00-kb-ingest.json` through `05-errors-health.json`, copies files into the `n8n` container, imports credentials (`--decrypted`) and workflows, activates/publishes workflows in order, restarts `n8n`, waits for `/healthz`, and cleans up temporary startup noise in `helpflow.ops_error_log`.
- **`scripts/export-workflows.sh`:** Replaces `__GROQ_MODEL__`, `__OPENROUTER_MODEL__`, `__CF_ACCOUNT_ID__`, and `http://localhost:5678` / `http://n8n:5678` in `workflows/*.json` using `.env` values (`PUBLIC_BASE_URL`, `CLOUDFLARE_ACCOUNT_ID`, etc.), validates JSON with `python3 -m json.tool`, ensures no local `5678` URLs remain, and writes deployable JSONs to `deploy/workflows/`.
- **`scripts/neon-setup.sh`:** Validates `NEON_DATABASE_URL_DIRECT` in `.env` (rejecting placeholders and `-pooler` endpoints, warning if `sslmode=require` is absent), applies `database/schema.sql`, and prints counts/status for `vector`/`pgcrypto` extensions, `helpflow` tables, and `helpflow.kb_documents`.
- **`scripts/deploy-verify.sh`:** Requires `PUBLIC_BASE_URL`, `HELPFLOW_ADMIN_TOKEN`, and `NEON_DATABASE_URL_DIRECT` in `.env`. Checks `GET ${PUBLIC_BASE_URL}/healthz` (`200`), `GET ${PUBLIC_BASE_URL}/webhook/helpflow/health` with `x-helpflow-admin-token` (`status=ok`, `db=ok`, `pgvector=ok`, `kb_chunks > 0`), runs a live `POST` to `/webhook/a1b2c3d4-e5f6-4789-9abc-def012345678/chat`, verifies persistence in Neon (`tickets >= 1`, `chunks > 0`, `indexed_docs > 0`), and deletes the synthetic test ticket afterward.

#### Frontend Sync Script & Database Schema
- **`demo-web/scripts/sync-kb.mjs`:** Reads `../knowledge-base/index.json` and each article's Markdown file, strips YAML front-matter, and writes `demo-web/src/data/kb.json`. Invoked automatically via `predev` and `prebuild` in `demo-web/package.json` (or manually via `npm run sync-kb`).
- **`database/init/01-extensions.sql` & `database/schema.sql`:** Enable `pgcrypto` and `vector` (`pgvector`) and define the `helpflow` schema (`tickets`, `messages`, `ticket_events`, `inbound_events`, `rate_limits`, `kb_documents`, `kb_ingest_staging`, `kb_ingest_runs`, `kb_ingest_pending`, `answer_sources`, `feedback`, `feedback_review_queue`, `ops_error_log`, plus PL/pgSQL functions `receive_chat_message`, `update_ticket_status`, `kb_finalize_ingest`, and `kb_search`) alongside `public.helpflow_kb_chunks` (`vector(384)` with an `hnsw` cosine index).

---

## How to Run Locally

### 1. Generate and Populate `.env`

```bash
./scripts/generate-env.sh
```

Edit `.env` to set your real provider credentials and endpoints (such as `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_API_TOKEN`, `GROQ_API_KEY`, `OPENROUTER_API_KEY`, `HELPFLOW_REVIEWER_ID`, and any deployment variables you plan to use). If needed, also configure `demo-web/.env` (for example `VITE_N8N_BASE_URL=http://127.0.0.1:5678`).

### 2. Start Services and Apply Schema

```bash
./scripts/demo-local.sh
./scripts/db-apply.sh
```

### 3. Import Workflows and Ingest the Knowledge Base

```bash
./scripts/n8n-import.sh
./scripts/kb-ingest-run.sh
```

*(Optional flags for `n8n-import.sh`: `--base-only` imports `WF-00` and base credentials/Cloudflare keys; `--chat-only` imports `WF-01`–`WF-05`.)*

### 4. Start the Frontend (`demo-web`)

```bash
cd demo-web
npm install
npm run dev
```

`predev` runs `node scripts/sync-kb.mjs` automatically before starting Vite.

---

## How to Deploy

### 1. Prepare Neon PostgreSQL and Export Workflows

Set `NEON_DATABASE_URL_DIRECT` (direct connection, not `-pooler`), `NEON_DATABASE_URL`, `PUBLIC_BASE_URL`, `RENDER_N8N_ENCRYPTION_KEY`, and your AI/auth tokens in `.env`, then run:

```bash
./scripts/neon-setup.sh
./scripts/export-workflows.sh
```

`export-workflows.sh` writes rendered workflow JSONs to `deploy/workflows/` and verifies that no `localhost:5678` or `n8n:5678` URLs remain.

### 2. Deploy n8n and Import/Ingest Against Target Environment

- **Container / Render Deployment:** Deploy using `Dockerfile` and `render.yaml` with your environment variables (`PUBLIC_BASE_URL`, `NEON_DATABASE_URL`, `NEON_DATABASE_URL_DIRECT`, `RENDER_N8N_ENCRYPTION_KEY`, `HELPFLOW_ADMIN_TOKEN`, `HELPFLOW_REVIEWER_TOKEN`, and LLM/Cloudflare keys), and import the workflows from `deploy/workflows/` into your target n8n instance.
- **Stage & Index KB into Neon:**

```bash
./scripts/kb-ingest-run.sh --neon
```

### 3. Verify Deployment

```bash
./scripts/deploy-verify.sh
```

This verifies public `/healthz`, protected `/webhook/helpflow/health`, end-to-end chat routing, and Neon persistence, cleaning up its test ticket afterward.

### 4. Build Frontend (`demo-web`) for Hosting

```bash
cd demo-web
VITE_N8N_BASE_URL="https://your-n8n-domain" npm run build
```

This runs `sync-kb.mjs`, `tsc -b`, and `vite build` into `demo-web/dist/`.
