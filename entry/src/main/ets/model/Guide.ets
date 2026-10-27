import { relationalStore } from '@kit.ArkData';

export interface GuideMedia {
  kind: string;
  path: string;
  uri: string;
}

export interface Guide {
  id: number;
  title: string;
  content: string;
  cover: string;
  media: GuideMedia[];
  author: string;
  createdAt: number;
  updatedAt: number;
}

export const EVENT_GUIDES_CHANGED: number = 9527;

interface GuideMediaRaw {
  k?: string;
  p?: string;
  u?: string;
}

export function parseGuideMedia(raw: string): GuideMedia[] {
  const trimmed: string = raw.trim();
  if (!trimmed.startsWith('[')) {
    return [];
  }
  try {
    const parsed: GuideMediaRaw[] = JSON.parse(trimmed) as GuideMediaRaw[];
    const out: GuideMedia[] = [];
    for (let i = 0; i < parsed.length; i++) {
      const r: GuideMediaRaw = parsed[i];
      if (typeof r.k === 'string' && typeof r.p === 'string') {
        out.push({
          kind: r.k,
          path: r.p,
          uri: typeof r.u === 'string' ? r.u : ''
        });
      }
    }
    return out;
  } catch (error) {
    return [];
  }
}

export function guideFromRow(row: relationalStore.ResultSet): Guide {
  return {
    id: row.getLong(row.getColumnIndex('id')),
    title: row.getString(row.getColumnIndex('title')),
    content: row.getString(row.getColumnIndex('content')),
    cover: row.getString(row.getColumnIndex('cover')),
    media: parseGuideMedia(row.getString(row.getColumnIndex('media_json'))),
    author: row.getString(row.getColumnIndex('author')),
    createdAt: row.getLong(row.getColumnIndex('created_at')),
    updatedAt: row.getLong(row.getColumnIndex('updated_at'))
  };
}
