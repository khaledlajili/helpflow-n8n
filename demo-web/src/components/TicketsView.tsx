import React, { useCallback, useEffect, useState } from 'react';
import type { DemoTicket } from '../api/helpflow';
import { fetchDemoState, submitTicketReview } from '../api/helpflow';

interface TicketsViewProps {
  refreshSignal: number;
}

export const TicketsView: React.FC<TicketsViewProps> = ({ refreshSignal }) => {
  const [tickets, setTickets] = useState<DemoTicket[]>([]);
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [onlyReview, setOnlyReview] = useState(false);
  const [selectedRef, setSelectedRef] = useState<string | null>(null);

  const [decision, setDecision] = useState<'approve' | 'edit_and_approve' | 'reject'>('approve');
  const [finalAnswer, setFinalAnswer] = useState('');
  const [reviewerNote, setReviewerNote] = useState('');
  const [submittingReview, setSubmittingReview] = useState(false);
  const [reviewFeedback, setReviewFeedback] = useState<string | null>(null);
  const [lastApprovedAnswerByRef, setLastApprovedAnswerByRef] = useState<Record<string, string>>({});

  const loadTickets = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const state = await fetchDemoState();
      setTickets(state.tickets);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Unable to load tickets from n8n.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    loadTickets();
  }, [loadTickets, refreshSignal]);

  const isReviewable = (t: DemoTicket) => t.status === 'awaiting_human';

  const visibleTickets = tickets.filter((t) =>
    onlyReview ? isReviewable(t) || t.route === 'human_review' : true,
  );

  const selectedTicket =
    visibleTickets.find((t) => t.public_ref === selectedRef) ?? visibleTickets[0] ?? null;

  const displayedAssistantMessage = selectedTicket
    ? lastApprovedAnswerByRef[selectedTicket.public_ref] ??
      (decision === 'edit_and_approve' && finalAnswer.trim()
        ? finalAnswer
        : selectedTicket.assistant_message || '—')
    : '—';

  const handleSelectTicket = (t: DemoTicket) => {
    setSelectedRef(t.public_ref);
    setFinalAnswer(lastApprovedAnswerByRef[t.public_ref] ?? t.assistant_message ?? '');
    setReviewerNote('');
    setReviewFeedback(null);
  };

  const handleReviewSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedTicket || !isReviewable(selectedTicket) || submittingReview) return;

    const trimmedFinal = finalAnswer.trim();
    if (decision === 'edit_and_approve' && !trimmedFinal) {
      setReviewFeedback('Please enter a final response before submitting Edit & Approve.');
      return;
    }

    setSubmittingReview(true);
    setReviewFeedback(null);
    try {
      await submitTicketReview({
        ticketRef: selectedTicket.public_ref,
        decision,
        finalAnswer: decision === 'edit_and_approve' ? trimmedFinal : undefined,
        reviewerNote,
      });

      if (decision === 'edit_and_approve' && trimmedFinal) {
        setLastApprovedAnswerByRef((prev) => ({
          ...prev,
          [selectedTicket.public_ref]: trimmedFinal,
        }));
      }

      setReviewFeedback(
        decision === 'edit_and_approve'
          ? `Approved with custom response for ${selectedTicket.public_ref}.`
          : `Decision "${decision}" recorded for ${selectedTicket.public_ref}.`,
      );
      setReviewerNote('');
      await loadTickets();
    } catch (err) {
      setReviewFeedback(err instanceof Error ? err.message : 'Failed to submit review');
    } finally {
      setSubmittingReview(false);
    }
  };

  const reviewCount = tickets.filter((t) => isReviewable(t)).length;

  return (
    <div className="panel tickets-layout">
      <div className="tickets-main">
        <div className="panel-toolbar">
          <div className="filter-group">
            <button
              type="button"
              className={`pill-btn ${!onlyReview ? 'is-active' : ''}`}
              onClick={() => setOnlyReview(false)}
            >
              All Tickets ({tickets.length})
            </button>
            <button
              type="button"
              className={`pill-btn ${onlyReview ? 'is-active' : ''}`}
              onClick={() => setOnlyReview(true)}
            >
              Awaiting Review ({reviewCount})
            </button>
          </div>
          <button type="button" className="btn btn-secondary btn-sm" onClick={loadTickets} disabled={loading}>
            {loading ? 'Refreshing…' : 'Refresh'}
          </button>
        </div>

        {error && <div className="alert-banner is-error">{error}</div>}

        <div className="ticket-list">
          {visibleTickets.map((t) => {
            const isSelected = selectedTicket?.public_ref === t.public_ref;
            const canReview = isReviewable(t);
            const listPreviewAnswer =
              lastApprovedAnswerByRef[t.public_ref] ?? t.assistant_message;

            return (
              <button
                key={t.public_ref}
                type="button"
                className={`ticket-card ${isSelected ? 'is-selected' : ''}`}
                onClick={() => handleSelectTicket(t)}
              >
                <div className="ticket-card-top">
                  <code className="ticket-ref">{t.public_ref}</code>
                  <span className={`badge ${canReview ? 'badge-warning' : 'badge-success'}`}>
                    {t.status}
                  </span>
                </div>
                <div className="ticket-preview">{t.user_message || '(No user message preview)'}</div>
                {listPreviewAnswer && (
                  <div className="ticket-reply-snippet">Reply: {listPreviewAnswer}</div>
                )}
                <div className="ticket-meta">
                  <span>Route: <strong>{t.route || 'n/a'}</strong></span>
                  {t.triage_category && <span>Category: {t.triage_category}</span>}
                </div>
              </button>
            );
          })}
          {!loading && visibleTickets.length === 0 && (
            <div className="empty-state">No tickets match the current filter.</div>
          )}
        </div>
      </div>

      <aside className="review-drawer">
        <h3>Ticket Detail & Human Review</h3>
        {selectedTicket ? (
          <div className="review-content">
            <div className="detail-box">
              <div className="detail-row">
                <span className="muted-label">Reference</span>
                <code>{selectedTicket.public_ref}</code>
              </div>
              <div className="detail-row">
                <span className="muted-label">Status / Route</span>
                <span>
                  {selectedTicket.status} · {selectedTicket.route || '—'}
                </span>
              </div>
              {selectedTicket.escalation_reason && (
                <div className="detail-row">
                  <span className="muted-label">Reason</span>
                  <span>{selectedTicket.escalation_reason}</span>
                </div>
              )}
              <div className="detail-block">
                <div className="muted-label">Customer Message</div>
                <p>{selectedTicket.user_message || '—'}</p>
              </div>
              <div className="detail-block">
                <div className="muted-label">
                  {lastApprovedAnswerByRef[selectedTicket.public_ref]
                    ? 'Final Approved Response'
                    : 'Assistant Draft / Reply'}
                </div>
                <p className="detail-response-text">{displayedAssistantMessage}</p>
              </div>
            </div>

            {isReviewable(selectedTicket) ? (
              <form className="review-form" onSubmit={handleReviewSubmit}>
                <label className="field-label">
                  <span>Reviewer Decision</span>
                  <select
                    className="select-input"
                    value={decision}
                    onChange={(e) => {
                      const next = e.target.value as 'approve' | 'edit_and_approve' | 'reject';
                      setDecision(next);
                      if (next === 'edit_and_approve' && !finalAnswer) {
                        setFinalAnswer(selectedTicket.assistant_message || '');
                      }
                    }}
                  >
                    <option value="approve">Approve</option>
                    <option value="edit_and_approve">Edit & Approve</option>
                    <option value="reject">Reject / Keep Escalated</option>
                  </select>
                </label>

                {decision === 'edit_and_approve' && (
                  <label className="field-label">
                    <span>Final Response</span>
                    <textarea
                      className="textarea-input"
                      rows={4}
                      value={finalAnswer}
                      onChange={(e) => setFinalAnswer(e.target.value)}
                      placeholder="Write the final response to show and record…"
                    />
                  </label>
                )}

                <label className="field-label">
                  <span>Reviewer Note (optional)</span>
                  <input
                    type="text"
                    className="text-input"
                    value={reviewerNote}
                    onChange={(e) => setReviewerNote(e.target.value)}
                    placeholder="Short note…"
                  />
                </label>

                <button
                  type="submit"
                  className="btn btn-primary full-width"
                  disabled={
                    submittingReview ||
                    (decision === 'edit_and_approve' && !finalAnswer.trim())
                  }
                >
                  {submittingReview ? 'Submitting…' : 'Submit Review'}
                </button>

                {reviewFeedback && <div className="alert-banner is-info">{reviewFeedback}</div>}
              </form>
            ) : (
              <div className="review-locked-card">
                <div className="review-locked-title">Review closed</div>
                <p>
                  This ticket is currently <strong>{selectedTicket.status}</strong> and is not awaiting human review.
                </p>
                {reviewFeedback && <div className="alert-banner is-info">{reviewFeedback}</div>}
              </div>
            )}
          </div>
        ) : (
          <div className="empty-state">Select a ticket to inspect.</div>
        )}
      </aside>
    </div>
  );
};
