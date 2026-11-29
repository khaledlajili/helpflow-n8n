import React, { useEffect, useMemo, useState } from 'react';
import ReactMarkdown from 'react-markdown';
import kbData from '../data/kb.json';

export interface KbArticle {
  id: string;
  slug: string;
  title: string;
  category: string;
  status: string;
  updated_at?: string;
  body: string;
}

interface KbViewProps {
  selectedArticleId: string | null;
  onSelectArticle: (id: string | null) => void;
}

const ARTICLES = kbData as KbArticle[];

export const KbView: React.FC<KbViewProps> = ({ selectedArticleId, onSelectArticle }) => {
  const [query, setQuery] = useState('');
  const [category, setCategory] = useState('all');

  const categories = useMemo(() => {
    const set = new Set<string>(['all']);
    for (const a of ARTICLES) {
      if (a.category) set.add(a.category);
    }
    return Array.from(set);
  }, []);

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return ARTICLES.filter((a) => {
      const matchesCat = category === 'all' || a.category === category;
      if (!matchesCat) return false;
      if (!q) return true;
      return (
        a.title.toLowerCase().includes(q) ||
        a.id.toLowerCase().includes(q) ||
        a.body.toLowerCase().includes(q)
      );
    });
  }, [query, category]);

  const activeArticle = useMemo(() => {
    if (selectedArticleId) {
      const found = ARTICLES.find(
        (a) =>
          a.id.toLowerCase() === selectedArticleId.toLowerCase() ||
          a.slug.toLowerCase() === selectedArticleId.toLowerCase(),
      );
      if (found) return found;
    }
    return filtered[0] ?? ARTICLES[0] ?? null;
  }, [selectedArticleId, filtered]);

  useEffect(() => {
    if (activeArticle && !selectedArticleId) {
      // keep default selection seamless
    }
  }, [activeArticle, selectedArticleId]);

  return (
    <div className="panel kb-layout">
      <aside className="kb-sidebar">
        <div className="kb-filters">
          <input
            type="search"
            className="text-input"
            placeholder="Search articles or IDs…"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
          />
          <div className="category-pills">
            {categories.map((cat) => (
              <button
                key={cat}
                type="button"
                className={`pill-btn ${category === cat ? 'is-active' : ''}`}
                onClick={() => setCategory(cat)}
              >
                {cat}
              </button>
            ))}
          </div>
        </div>

        <div className="kb-list">
          {filtered.map((art) => {
            const isSelected = activeArticle?.id === art.id;
            return (
              <button
                key={art.id}
                type="button"
                className={`kb-item ${isSelected ? 'is-selected' : ''}`}
                onClick={() => onSelectArticle(art.id)}
              >
                <div className="kb-item-top">
                  <span className="badge badge-subtle">{art.category}</span>
                  <code className="kb-id">{art.id}</code>
                </div>
                <div className="kb-item-title">{art.title}</div>
              </button>
            );
          })}
          {filtered.length === 0 && (
            <div className="empty-state">No matching articles in knowledge base.</div>
          )}
        </div>
      </aside>

      <article className="kb-reader">
        {activeArticle ? (
          <>
            <header className="kb-reader-header">
              <div className="meta-badges">
                <span className="badge badge-accent">{activeArticle.category}</span>
                <code className="mono-pill">{activeArticle.id}</code>
                {activeArticle.updated_at && (
                  <span className="muted-label">Updated {activeArticle.updated_at}</span>
                )}
              </div>
              <h2>{activeArticle.title}</h2>
            </header>
            <div className="markdown-body">
              <ReactMarkdown>{activeArticle.body}</ReactMarkdown>
            </div>
          </>
        ) : (
          <div className="empty-state">Select an article to inspect its markdown content.</div>
        )}
      </article>
    </div>
  );
};
