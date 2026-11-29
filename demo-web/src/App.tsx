import { useCallback, useEffect, useState } from 'react';
import type { DemoStats } from './api/helpflow';
import { fetchDemoState, N8N_BASE_URL } from './api/helpflow';
import { ChatView } from './components/ChatView';
import { KbView } from './components/KbView';
import { TicketsView } from './components/TicketsView';
import './index.css';

type Tab = 'chat' | 'kb' | 'tickets';

export function App() {
  const [activeTab, setActiveTab] = useState<Tab>('chat');
  const [selectedArticleId, setSelectedArticleId] = useState<string | null>(null);
  const [stats, setStats] = useState<DemoStats | null>(null);
  const [statsOnline, setStatsOnline] = useState<boolean>(false);
  const [refreshSignal, setRefreshSignal] = useState<number>(0);

  const refreshStats = useCallback(async () => {
    try {
      const data = await fetchDemoState();
      setStats(data.stats);
      setStatsOnline(true);
    } catch {
      setStatsOnline(false);
    }
  }, []);

  useEffect(() => {
    refreshStats();
  }, [refreshStats, refreshSignal]);

  const handleOpenArticleFromChat = (sourceId: string) => {
    setSelectedArticleId(sourceId);
    setActiveTab('kb');
  };

  const handleDataMutation = () => {
    setRefreshSignal((n) => n + 1);
  };

  return (
    <div className="app-shell">
      <header className="topbar">
        <div className="brand-block">
          <div className="brand-mark">HF</div>
          <div>
            <h1>HelpFlow Support Demo</h1>
            <p className="subtitle">RAG Support · Escalation & Review · Static Knowledge Base</p>
          </div>
        </div>

        <nav className="nav-tabs" aria-label="Primary views">
          <button
            type="button"
            className={`nav-tab ${activeTab === 'chat' ? 'is-active' : ''}`}
            onClick={() => setActiveTab('chat')}
          >
            Support Chat
          </button>
          <button
            type="button"
            className={`nav-tab ${activeTab === 'kb' ? 'is-active' : ''}`}
            onClick={() => setActiveTab('kb')}
          >
            Knowledge Base
          </button>
          <button
            type="button"
            className={`nav-tab ${activeTab === 'tickets' ? 'is-active' : ''}`}
            onClick={() => setActiveTab('tickets')}
          >
            Tickets & Review
            {stats && stats.awaiting_human > 0 && (
              <span className="count-pill">{stats.awaiting_human}</span>
            )}
          </button>
        </nav>

        <div className="status-strip" title={`Endpoint: ${N8N_BASE_URL}`}>
          <span className={`status-dot ${statsOnline ? 'is-online' : 'is-offline'}`} />
          <span className="status-text">
            {statsOnline && stats
              ? `${stats.kb_chunks} chunks · ${stats.tickets_total} tickets`
              : 'n8n state idle'}
          </span>
        </div>
      </header>

      <main className="main-container">
        {activeTab === 'chat' && (
          <ChatView
            onOpenArticle={handleOpenArticleFromChat}
            onTicketCreated={handleDataMutation}
          />
        )}
        {activeTab === 'kb' && (
          <KbView
            selectedArticleId={selectedArticleId}
            onSelectArticle={(id) => setSelectedArticleId(id)}
          />
        )}
        {activeTab === 'tickets' && <TicketsView refreshSignal={refreshSignal} />}
      </main>
    </div>
  );
}

export default App;
