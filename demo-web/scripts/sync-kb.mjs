import fs from 'node:fs';
import path from 'node:path';

const kbDir = path.resolve('../knowledge-base');
const outDir = path.resolve('./src/data');
fs.mkdirSync(outDir, { recursive: true });

const rawIndex = JSON.parse(fs.readFileSync(path.join(kbDir, 'index.json'), 'utf8'));
const list = Array.isArray(rawIndex)
  ? rawIndex
  : Array.isArray(rawIndex.articles)
  ? rawIndex.articles
  : Array.isArray(rawIndex.documents)
  ? rawIndex.documents
  : [];

const articles = list.map((item) => {
  const id = item.id || item.slug;
  const candidateFiles = [
    item.file,
    item.path,
    `${id}.md`,
    `${item.slug}.md`,
  ].filter(Boolean);

  let raw = '';
  for (const rel of candidateFiles) {
    const full = path.resolve(kbDir, rel);
    if (fs.existsSync(full) && fs.statSync(full).isFile()) {
      raw = fs.readFileSync(full, 'utf8');
      break;
    }
  }

  const body = raw.replace(/^---\s*\n[\s\S]*?\n---\s*\n?/, '').trim();
  return {
    id,
    slug: item.slug || id,
    title: item.title || id,
    category: item.category || 'general',
    status: item.status || 'active',
    updated_at: item.updated_at || item.last_updated || '',
    body,
  };
});

fs.writeFileSync(path.join(outDir, 'kb.json'), JSON.stringify(articles, null, 2));
console.log(`Synced ${articles.length} KB articles -> src/data/kb.json`);
