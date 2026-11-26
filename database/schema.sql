-- ===========================================================================
-- HelpFlow application schema
-- Target: PostgreSQL 16 with pgcrypto and vector extensions enabled.
-- All HelpFlow objects live in `helpflow`, except `public.helpflow_kb_chunks`
-- (kept in `public` so n8n's LangChain PGVector node works cleanly).
-- Idempotent: safe to re-run.
-- ===========================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS vector;

CREATE SCHEMA IF NOT EXISTS helpflow;

-- ---------------------------------------------------------------- helpers --
CREATE OR REPLACE FUNCTION helpflow.hash_text(p text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
SELECT encode(digest(p, 'sha256'), 'hex');
$$;

CREATE OR REPLACE FUNCTION helpflow.make_public_ref()
RETURNS text LANGUAGE sql VOLATILE AS $$
SELECT 'TKT-' || to_char(now(), 'YYYYMMDD') || '-' ||
       upper(substr(encode(gen_random_bytes(6), 'hex'), 1, 12));
$$;

CREATE OR REPLACE FUNCTION helpflow.set_updated_at()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at = now();
RETURN NEW;
END;
$$;

-- -------------------------------------------------------------- tickets ---
CREATE TABLE IF NOT EXISTS helpflow.tickets (
                                                id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    public_ref        text NOT NULL UNIQUE DEFAULT helpflow.make_public_ref(),
    session_key_hash  text NOT NULL,
    subject           text,
    category          text NOT NULL DEFAULT 'other'
    CHECK (category IN (
           'account_access','billing','bug_or_outage','product_how_to',
           'integrations','data_privacy_or_deletion','feature_request','other')),
    priority          text NOT NULL DEFAULT 'P3'
    CHECK (priority IN ('P1','P2','P3','P4')),
    status            text NOT NULL DEFAULT 'open'
    CHECK (status IN (
           'open','triaged','awaiting_human','awaiting_approval',
           'answered','escalated','resolved','closed','failed')),
    route             text NOT NULL DEFAULT 'pending'
    CHECK (route IN ('pending','auto_answer','human_review','failed')),
    assignee_group    text,
    reason_code       text,
    needs_human       boolean NOT NULL DEFAULT false,
    triage_json       jsonb,
    created_at        timestamptz NOT NULL DEFAULT now(),
    updated_at        timestamptz NOT NULL DEFAULT now()
    );

CREATE INDEX IF NOT EXISTS idx_tickets_status_created
    ON helpflow.tickets (status, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_tickets_priority_created
    ON helpflow.tickets (priority, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_tickets_session
    ON helpflow.tickets (session_key_hash);
CREATE INDEX IF NOT EXISTS idx_tickets_public_ref
    ON helpflow.tickets (public_ref);

DROP TRIGGER IF EXISTS trg_tickets_set_updated_at ON helpflow.tickets;
CREATE TRIGGER trg_tickets_set_updated_at
    BEFORE UPDATE ON helpflow.tickets
    FOR EACH ROW EXECUTE FUNCTION helpflow.set_updated_at();

-- ------------------------------------------------------------- messages ---
CREATE TABLE IF NOT EXISTS helpflow.messages (
                                                 id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    ticket_id          uuid NOT NULL REFERENCES helpflow.tickets(id) ON DELETE CASCADE,
    role               text NOT NULL CHECK (role IN ('customer','assistant','system','reviewer')),
    redacted_content   text NOT NULL,
    content_hash       text NOT NULL,
    source_message_id  text,
    model_id           text,
    prompt_version     text,
    created_at         timestamptz NOT NULL DEFAULT now()
    );

CREATE INDEX IF NOT EXISTS idx_messages_ticket_created
    ON helpflow.messages (ticket_id, created_at);
CREATE INDEX IF NOT EXISTS idx_messages_content_hash
    ON helpflow.messages (content_hash);
CREATE UNIQUE INDEX IF NOT EXISTS uq_messages_ticket_source_msg
    ON helpflow.messages (ticket_id, source_message_id)
    WHERE source_message_id IS NOT NULL;

-- -------------------------------------------------------- ticket_events ---
CREATE TABLE IF NOT EXISTS helpflow.ticket_events (
                                                      id             bigserial PRIMARY KEY,
                                                      ticket_id      uuid NOT NULL REFERENCES helpflow.tickets(id) ON DELETE CASCADE,
    event_type     text NOT NULL CHECK (event_type IN (
                                        'ticket_created','message_received','triage_classified','triage_overridden',
                                        'retrieval_completed','draft_generated','draft_validated','draft_rejected',
                                        'escalated','status_changed','approved','rejected','feedback_received',
                                        'provider_error','prompt_injection','idempotent_replay','resolved'
                                                      )),
    actor_type     text NOT NULL CHECK (actor_type IN ('system','model','human','customer')),
    actor_ref      text,
    reason_code    text,
    metadata_json  jsonb NOT NULL DEFAULT '{}'::jsonb,
    created_at     timestamptz NOT NULL DEFAULT now()
    );

CREATE INDEX IF NOT EXISTS idx_ticket_events_ticket_created
    ON helpflow.ticket_events (ticket_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_ticket_events_event_type
    ON helpflow.ticket_events (event_type);

-- ---------------------------------------------------- inbound_events -------
CREATE TABLE IF NOT EXISTS helpflow.inbound_events (
                                                       id               bigserial PRIMARY KEY,
                                                       idempotency_key  text NOT NULL UNIQUE,
                                                       kind             text NOT NULL CHECK (kind IN (
                                                       'chat_message','feedback','approval_action','demo_lookup')),
    ticket_id        uuid REFERENCES helpflow.tickets(id) ON DELETE SET NULL,
    payload_hash     text NOT NULL,
    received_at      timestamptz NOT NULL DEFAULT now()
    );

CREATE INDEX IF NOT EXISTS idx_inbound_events_kind
    ON helpflow.inbound_events (kind);

-- ----------------------------------------------------------- rate_limits ----
CREATE TABLE IF NOT EXISTS helpflow.rate_limits (
                                                    session_key_hash  text NOT NULL,
                                                    window_start      timestamptz NOT NULL,
                                                    window_seconds    integer NOT NULL DEFAULT 3600,
                                                    request_count     integer NOT NULL DEFAULT 0,
                                                    PRIMARY KEY (session_key_hash, window_start, window_seconds)
    );

-- ------------------------------------------------------- kb_documents ------
CREATE TABLE IF NOT EXISTS helpflow.kb_documents (
                                                     id               text PRIMARY KEY,
                                                     title            text NOT NULL,
                                                     version          integer NOT NULL DEFAULT 1,
                                                     status           text NOT NULL CHECK (status IN ('draft','active','inactive')),
    category         text NOT NULL,
    source_url       text,
    content_hash     text NOT NULL,
    last_indexed_at  timestamptz,
    created_at       timestamptz NOT NULL DEFAULT now(),
    updated_at       timestamptz NOT NULL DEFAULT now()
    );

CREATE INDEX IF NOT EXISTS idx_kb_documents_status
    ON helpflow.kb_documents (status, category);

DROP TRIGGER IF EXISTS trg_kb_documents_set_updated_at ON helpflow.kb_documents;
CREATE TRIGGER trg_kb_documents_set_updated_at
    BEFORE UPDATE ON helpflow.kb_documents
    FOR EACH ROW EXECUTE FUNCTION helpflow.set_updated_at();

-- ------------------------------------------------- kb_ingest_staging -------
CREATE TABLE IF NOT EXISTS helpflow.kb_ingest_staging (
                                                          id            text PRIMARY KEY,
                                                          title         text NOT NULL,
                                                          category      text NOT NULL,
                                                          source_url    text,
                                                          version       integer NOT NULL,
                                                          content_hash  text NOT NULL,
                                                          body          text NOT NULL,
                                                          staged_at     timestamptz NOT NULL DEFAULT now()
    );

-- --------------------------------------------------- kb_ingest_runs --------
CREATE TABLE IF NOT EXISTS helpflow.kb_ingest_runs (
                                                       run_id             text PRIMARY KEY,
                                                       started_at         timestamptz NOT NULL DEFAULT now(),
    finished_at        timestamptz,
    status             text NOT NULL DEFAULT 'running'
    CHECK (status IN ('running','succeeded','failed')),
    documents_staged   integer,
    documents_pending  integer,
    documents_active   integer,
    documents_indexed  integer,
    chunks_total       integer,
    error              text
    );

-- ------------------------------------------------- kb_ingest_pending -------
CREATE OR REPLACE VIEW helpflow.kb_ingest_pending AS
SELECT s.id, s.title, s.category, s.source_url, s.version, s.content_hash, s.body
FROM helpflow.kb_ingest_staging s
         LEFT JOIN helpflow.kb_documents d ON d.id = s.id
WHERE d.id IS NULL
   OR d.last_indexed_at IS NULL
   OR d.content_hash IS DISTINCT FROM s.content_hash;

-- ------------------------------------------------- pgvector chunks ---------
CREATE TABLE IF NOT EXISTS public.helpflow_kb_chunks (
                                                         id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    text       text,
    metadata   jsonb,
    embedding  vector(384)
    );

CREATE INDEX IF NOT EXISTS idx_helpflow_kb_chunks_embedding
    ON public.helpflow_kb_chunks USING hnsw (embedding vector_cosine_ops);

CREATE INDEX IF NOT EXISTS idx_helpflow_kb_chunks_document
    ON public.helpflow_kb_chunks ((metadata->>'document_id'));

-- ------------------------------------------------------- answer_sources ----
CREATE TABLE IF NOT EXISTS helpflow.answer_sources (
                                                       id               bigserial PRIMARY KEY,
                                                       message_id       uuid NOT NULL REFERENCES helpflow.messages(id) ON DELETE CASCADE,
    document_id      text NOT NULL,
    chunk_id         text,
    rank             integer NOT NULL,
    retrieval_score  real,
    created_at       timestamptz NOT NULL DEFAULT now(),
    UNIQUE (message_id, document_id, chunk_id)
    );

CREATE INDEX IF NOT EXISTS idx_answer_sources_message
    ON helpflow.answer_sources (message_id);
CREATE INDEX IF NOT EXISTS idx_answer_sources_document
    ON helpflow.answer_sources (document_id);

-- ------------------------------------------------------------- feedback ----
CREATE TABLE IF NOT EXISTS helpflow.feedback (
                                                 id                   bigserial PRIMARY KEY,
                                                 ticket_id            uuid NOT NULL REFERENCES helpflow.tickets(id) ON DELETE CASCADE,
    rating               text NOT NULL CHECK (rating IN ('helpful','not_helpful','handed_to_human')),
    comment_redacted     text,
    idempotency_key      text,
    review_status        text NOT NULL DEFAULT 'none'
    CHECK (review_status IN ('none','queued','reviewed','dismissed')),
    answer_used_sources  boolean NOT NULL DEFAULT false,
    created_at           timestamptz NOT NULL DEFAULT now()
    );

CREATE UNIQUE INDEX IF NOT EXISTS uq_feedback_idempotency
    ON helpflow.feedback (idempotency_key);
CREATE INDEX IF NOT EXISTS idx_feedback_ticket
    ON helpflow.feedback (ticket_id);
CREATE INDEX IF NOT EXISTS idx_feedback_review_status
    ON helpflow.feedback (review_status, created_at);

CREATE OR REPLACE VIEW helpflow.feedback_review_queue AS
SELECT f.id                AS feedback_id,
       f.ticket_id,
       t.public_ref        AS ticket_ref,
       f.rating,
       f.comment_redacted,
       f.answer_used_sources,
       f.created_at
FROM helpflow.feedback f
         JOIN helpflow.tickets t ON t.id = f.ticket_id
WHERE f.rating = 'not_helpful'
  AND f.review_status = 'queued'
ORDER BY f.created_at ASC;

-- --------------------------------------------------------- ops_error_log ---
CREATE TABLE IF NOT EXISTS helpflow.ops_error_log (
                                                      id             bigserial PRIMARY KEY,
                                                      execution_id   text,
                                                      workflow_id    text,
                                                      workflow_name  text,
                                                      node_name      text,
                                                      error_class    text,
                                                      error_message  text,
                                                      ticket_ref     text,
                                                      occurred_at    timestamptz NOT NULL DEFAULT now(),
    metadata_json  jsonb NOT NULL DEFAULT '{}'::jsonb
    );

CREATE INDEX IF NOT EXISTS idx_ops_error_log_occurred
    ON helpflow.ops_error_log (occurred_at DESC);
CREATE INDEX IF NOT EXISTS idx_ops_error_log_workflow
    ON helpflow.ops_error_log (workflow_name, occurred_at DESC);

-- ------------------------------------------------------------ functions ----
CREATE OR REPLACE FUNCTION helpflow.receive_chat_message(
  p_session_key_hash   text,
  p_idempotency_key    text,
  p_payload_hash       text,
  p_subject            text,
  p_redacted_content   text,
  p_content_hash       text,
  p_source_message_id  text DEFAULT NULL
)
RETURNS TABLE (ticket_ref text, ticket_id uuid, message_id uuid, is_new boolean)
LANGUAGE plpgsql AS $func$
DECLARE
v_existing_ticket uuid;
  v_ticket_id       uuid;
  v_message_id      uuid;
  v_public_ref      text;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtext('helpflow.inbound:' || p_idempotency_key));

SELECT ie.ticket_id INTO v_existing_ticket
FROM helpflow.inbound_events ie
WHERE ie.idempotency_key = p_idempotency_key;

IF FOUND THEN
    IF v_existing_ticket IS NULL THEN
      RAISE EXCEPTION 'idempotency key % exists but is not linked to a ticket',
        p_idempotency_key;
END IF;

SELECT m.id INTO v_message_id
FROM helpflow.messages m
WHERE m.ticket_id = v_existing_ticket
  AND (p_source_message_id IS NULL OR m.source_message_id = p_source_message_id)
ORDER BY m.created_at ASC
    LIMIT 1;

SELECT t.public_ref INTO v_public_ref
FROM helpflow.tickets t
WHERE t.id = v_existing_ticket;

INSERT INTO helpflow.ticket_events (ticket_id, event_type, actor_type, metadata_json)
VALUES (v_existing_ticket, 'idempotent_replay', 'system',
        jsonb_build_object('idempotency_key', p_idempotency_key));

RETURN QUERY SELECT v_public_ref, v_existing_ticket, v_message_id, false;
RETURN;
END IF;

INSERT INTO helpflow.tickets (session_key_hash, subject, status, route)
VALUES (p_session_key_hash, p_subject, 'open', 'pending')
    RETURNING id, public_ref INTO v_ticket_id, v_public_ref;

INSERT INTO helpflow.messages (ticket_id, role, redacted_content, content_hash, source_message_id)
VALUES (v_ticket_id, 'customer', p_redacted_content, p_content_hash, p_source_message_id)
    RETURNING id INTO v_message_id;

INSERT INTO helpflow.ticket_events (ticket_id, event_type, actor_type, metadata_json)
VALUES (v_ticket_id, 'ticket_created', 'system',
        jsonb_build_object('channel', 'chat', 'idempotency_key', p_idempotency_key));

INSERT INTO helpflow.ticket_events (ticket_id, event_type, actor_type, metadata_json)
VALUES (v_ticket_id, 'message_received', 'customer',
        jsonb_build_object('message_id', v_message_id, 'content_hash', p_content_hash));

INSERT INTO helpflow.inbound_events (idempotency_key, kind, ticket_id, payload_hash)
VALUES (p_idempotency_key, 'chat_message', v_ticket_id, p_payload_hash);

RETURN QUERY SELECT v_public_ref, v_ticket_id, v_message_id, true;
END;
$func$;

CREATE OR REPLACE FUNCTION helpflow.update_ticket_status(
  p_ticket_id    uuid,
  p_new_status   text,
  p_actor_type   text    DEFAULT 'system',
  p_reason_code  text    DEFAULT NULL,
  p_metadata     jsonb   DEFAULT '{}'::jsonb
)
RETURNS void LANGUAGE plpgsql AS $func$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM helpflow.tickets WHERE id = p_ticket_id) THEN
    RAISE EXCEPTION 'ticket % not found', p_ticket_id;
END IF;

UPDATE helpflow.tickets SET status = p_new_status WHERE id = p_ticket_id;

INSERT INTO helpflow.ticket_events
(ticket_id, event_type, actor_type, reason_code, metadata_json)
VALUES
    (p_ticket_id, 'status_changed', p_actor_type, p_reason_code,
     jsonb_build_object('new_status', p_new_status) || p_metadata);
END;
$func$;

CREATE OR REPLACE FUNCTION helpflow.kb_finalize_ingest(p_run_id text)
RETURNS jsonb
LANGUAGE plpgsql AS $func$
DECLARE
v_staged    integer;
  v_pending   integer;
  v_active    integer;
  v_indexed   integer;
  v_chunks    integer;
BEGIN
SELECT count(*) INTO v_staged FROM helpflow.kb_ingest_staging;

UPDATE helpflow.kb_documents d
SET status = 'inactive'
WHERE d.status = 'active'
  AND NOT EXISTS (SELECT 1 FROM helpflow.kb_ingest_staging s WHERE s.id = d.id);

DELETE FROM public.helpflow_kb_chunks c
WHERE NOT EXISTS (
    SELECT 1
    FROM helpflow.kb_documents d
    WHERE d.id = c.metadata->>'document_id'
      AND d.status = 'active'
);

INSERT INTO helpflow.kb_documents
(id, title, version, status, category, source_url, content_hash)
SELECT s.id, s.title, s.version, 'active', s.category, s.source_url, s.content_hash
FROM helpflow.kb_ingest_staging s
    ON CONFLICT (id) DO UPDATE
                            SET title        = EXCLUDED.title,
                            version      = EXCLUDED.version,
                            status       = 'active',
                            category     = EXCLUDED.category,
                            source_url   = EXCLUDED.source_url,
                            content_hash = EXCLUDED.content_hash,
                            last_indexed_at = CASE
                            WHEN helpflow.kb_documents.content_hash IS DISTINCT FROM EXCLUDED.content_hash
                            THEN NULL
                            ELSE helpflow.kb_documents.last_indexed_at
END,
        updated_at   = now();

UPDATE helpflow.kb_documents d
SET last_indexed_at = COALESCE(d.last_indexed_at, now())
WHERE EXISTS (
    SELECT 1 FROM public.helpflow_kb_chunks c
    WHERE c.metadata->>'document_id' = d.id
      AND c.metadata->>'content_hash' = d.content_hash
);

SELECT count(*) INTO v_pending FROM helpflow.kb_ingest_pending;
SELECT count(*) INTO v_active  FROM helpflow.kb_documents WHERE status = 'active';
SELECT count(*) INTO v_indexed FROM helpflow.kb_documents
WHERE status = 'active' AND last_indexed_at IS NOT NULL;
SELECT count(*) INTO v_chunks  FROM public.helpflow_kb_chunks;

UPDATE helpflow.kb_ingest_runs
SET status            = 'succeeded',
    finished_at       = now(),
    documents_staged  = v_staged,
    documents_pending = v_pending,
    documents_active  = v_active,
    documents_indexed = v_indexed,
    chunks_total      = v_chunks
WHERE run_id = p_run_id;

RETURN jsonb_build_object(
        'run_id',            p_run_id,
        'status',            'succeeded',
        'documents_staged',  v_staged,
        'documents_pending', v_pending,
        'documents_active',  v_active,
        'documents_indexed', v_indexed,
        'chunks_total',      v_chunks
       );
END;
$func$;

CREATE OR REPLACE FUNCTION helpflow.kb_search(p_query vector(384), p_limit integer DEFAULT 5)
RETURNS TABLE (
  document_id text,
  title       text,
  chunk_id    uuid,
  content     text,
  score       real
)
LANGUAGE sql STABLE AS $func$
SELECT c.metadata->>'document_id' AS document_id,
    c.metadata->>'title'       AS title,
    c.id                       AS chunk_id,
    c.text                     AS content,
    (1 - (c.embedding <=> p_query))::real AS score
FROM public.helpflow_kb_chunks c
    JOIN helpflow.kb_documents d
ON d.id = c.metadata->>'document_id'
    AND d.status = 'active'
WHERE c.metadata->>'document_id' IS NOT NULL
ORDER BY c.embedding <=> p_query
    LIMIT p_limit;
$func$;