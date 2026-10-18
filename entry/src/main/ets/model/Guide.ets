import { relationalStore } from '@kit.ArkData';

/** 攻略媒体条目：kind 为 'image' | 'video'，path 为沙箱内拷贝路径，uri 为原始媒体库 uri（临时授权） */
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

/** 攻略列表刷新事件 ID（GuideEditPage 发布，GuidePage 订阅） */
export const EVENT_GUIDES_CHANGED: number = 9527;

interface GuideMediaRaw {
  k?: string;
  p?: string;
  u?: string;
}

/** 解析 media_json 列，容错处理历史/异常数据 */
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

/** 从查询结果行构造 Guide（调用方保证游标定位在当前行） */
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
