const RAW_BASE = (import.meta.env.VITE_N8N_BASE_URL || 'http://127.0.0.1:5678').replace(/\/+$/, '');
export const N8N_BASE_URL = RAW_BASE;

export const CHAT_WEBHOOK_URL = `${RAW_BASE}/webhook/a1b2c3d4-e5f6-4789-9abc-def012345678/chat`;
export const FEEDBACK_WEBHOOK_URL = `${RAW_BASE}/webhook/helpflow/feedback`;
export const REVIEW_WEBHOOK_URL = `${RAW_BASE}/webhook/helpflow/review`;
export const DEMO_STATE_WEBHOOK_URL = `${RAW_BASE}/webhook/helpflow/demo-state`;

export interface SourceRefItem {
  id: string;
  label: string;
}

export interface ChatResponsePayload {
  output?: string;
  reply?: string;
  answer?: string;
  message?: string;
  sessionId?: string;
  ticket_ref?: string;
  route?: string;
  sources?: unknown[];
  source_ids?: unknown[];
  [key: string]: unknown;
}

export interface DemoStats {
  tickets_total: number;
  awaiting_human: number;
  kb_chunks: number;
}

export interface DemoTicket {
  public_ref: string;
  status: string;
  route: string | null;
  triage_category: string | null;
  escalation_reason: string | null;
  created_at: string;
  updated_at: string;
  user_message: string | null;
  assistant_message: string | null;
}

export interface DemoStateResponse {
  stats: DemoStats;
  tickets: DemoTicket[];
}

export function normalizeSources(rawSources: unknown): SourceRefItem[] {
  if (!Array.isArray(rawSources)) return [];
  const seen = new Set<string>();
  const out: SourceRefItem[] = [];

  for (const item of rawSources) {
    if (typeof item === 'string') {
      const id = item.trim();
      if (id && !seen.has(id)) {
        seen.add(id);
        out.push({ id, label: id });
      }
    } else if (item && typeof item === 'object') {
      const obj = item as Record<string, unknown>;
      const idVal = obj.document_id ?? obj.documentId ?? obj.id ?? obj.slug ?? obj.source_id ?? '';
      const id = String(idVal).trim();
      const titleVal = obj.title ?? obj.name ?? id;
      const label = String(titleVal || id).trim();
      if (id && !seen.has(id)) {
        seen.add(id);
        out.push({ id, label: label || id });
      }
    }
  }

  return out;
}

export async function sendChatMessage(params: {
  message: string;
  sessionId: string;
  idempotencyKey: string;
}): Promise<{ data: ChatResponsePayload; raw: unknown; status: number }> {
  const res = await fetch(CHAT_WEBHOOK_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      action: 'sendMessage',
      chatInput: params.message,
      message: params.message,
      sessionId: params.sessionId,
      session_id: params.sessionId,
      messageId: params.idempotencyKey,
      idempotency_key: params.idempotencyKey,
    }),
  });

  const text = await res.text();
  let parsed: unknown = text;
  try {
    parsed = JSON.parse(text);
  } catch {
    // keep raw text
  }

  if (!res.ok) {
    throw new Error(`Chat request failed (${res.status}): ${text}`);
  }

  const obj = Array.isArray(parsed) ? (parsed[0] ?? {}) : (parsed ?? {});
  return {
    data: obj as ChatResponsePayload,
    raw: parsed,
    status: res.status,
  };
}

export async function sendFeedback(params: {
  ticketRef: string;
  rating: 'helpful' | 'not_helpful';
  comment?: string;
}): Promise<void> {
  const idempotencyKey = `fb-${params.ticketRef}-${params.rating}-${crypto.randomUUID()}`;
  const res = await fetch(FEEDBACK_WEBHOOK_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      ticket_ref: params.ticketRef,
      rating: params.rating,
      comment: params.comment ?? '',
      idempotency_key: idempotencyKey,
    }),
  });
  if (!res.ok) {
    const errText = await res.text();
    throw new Error(`Feedback failed (${res.status}): ${errText}`);
  }
}

export async function submitTicketReview(params: {
  ticketRef: string;
  decision: 'approve' | 'edit_and_approve' | 'reject';
  finalAnswer?: string;
  reviewerNote?: string;
}): Promise<void> {
  const res = await fetch(REVIEW_WEBHOOK_URL, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      ticket_ref: params.ticketRef,
      action: params.decision,
      decision: params.decision,
      final_answer: params.finalAnswer ?? '',
      answer: params.finalAnswer ?? '',
      note: params.reviewerNote ?? '',
      reviewer: 'demo-reviewer',
    }),
  });

  if (!res.ok) {
    const errText = await res.text();
    throw new Error(`Review submission failed (${res.status}): ${errText}`);
  }
}

export async function fetchDemoState(): Promise<DemoStateResponse> {
  const res = await fetch(DEMO_STATE_WEBHOOK_URL, {
    method: 'GET',
    headers: { Accept: 'application/json' },
  });
  const text = await res.text();
  if (!res.ok) {
    throw new Error(`Demo state failed (${res.status}): ${text}`);
  }
  const parsed = JSON.parse(text);
  const root = Array.isArray(parsed) ? (parsed[0] ?? {}) : (parsed ?? {});
  const statsRaw = root.stats ?? root;

  return {
    stats: {
      tickets_total: Number(statsRaw.tickets_total ?? 0),
      awaiting_human: Number(statsRaw.awaiting_human ?? 0),
      kb_chunks: Number(statsRaw.kb_chunks ?? 0),
    },
    tickets: Array.isArray(root.tickets) ? root.tickets : [],
  };
}
