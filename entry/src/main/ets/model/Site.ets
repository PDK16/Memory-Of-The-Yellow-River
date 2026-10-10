import { relationalStore } from '@kit.ArkData';

export interface PoemEntry {
  title: string;
  author: string;
  body: string;
  note: string;
}

interface PoemRaw {
  t?: string;
  a?: string;
  b?: string;
  n?: string;
}

export interface Site {
  id: number;
  name: string;
  era: string;
  type: string;
  city: string;
  lng: number;
  lat: number;
  intro: string;
  archaeology: string;
  events: string;
  poems: string;
  poemList: PoemEntry[];
  tourism: string;
  images: string[];
}

/**
 * 解析 sites.poems 字段：
 * 新格式为 JSON 数组字符串 [{"t","a","b","n"}]；
 * 兼容旧格式（纯文本短句）——回落为单条"题咏"条目。
 */
export function parsePoems(raw: string): PoemEntry[] {
  const trimmed: string = raw.trim();
  if (trimmed.startsWith('[')) {
    try {
      const arr: PoemRaw[] = JSON.parse(trimmed) as PoemRaw[];
      const out: PoemEntry[] = [];
      for (let i = 0; i < arr.length; i++) {
        const r: PoemRaw = arr[i];
        if (typeof r.t === 'string' && r.t !== '' &&
          typeof r.a === 'string' && r.a !== '' &&
          typeof r.b === 'string' && r.b !== '') {
          const entry: PoemEntry = {
            title: r.t,
            author: r.a,
            body: r.b,
            note: typeof r.n === 'string' ? r.n : ''
          };
          out.push(entry);
        }
      }
      if (out.length > 0) {
        return out;
      }
    } catch (error) {
      // 走旧格式回落
    }
  }
  if (trimmed === '') {
    return [];
  }
  const legacy: PoemEntry = { title: '题咏', author: '佚名', body: trimmed, note: '' };
  return [legacy];
}

export function siteFromRow(row: relationalStore.ResultSet): Site {
  const imagesRaw: string = row.getString(row.getColumnIndex('images'));
  const images: string[] = imagesRaw === '' ? [] : imagesRaw.split(',').filter((s: string) => s !== '');
  const poemsRaw: string = row.getString(row.getColumnIndex('poems'));
  return {
    id: row.getLong(row.getColumnIndex('id')),
    name: row.getString(row.getColumnIndex('name')),
    era: row.getString(row.getColumnIndex('era')),
    type: row.getString(row.getColumnIndex('type')),
    city: row.getString(row.getColumnIndex('city')),
    lng: row.getDouble(row.getColumnIndex('lng')),
    lat: row.getDouble(row.getColumnIndex('lat')),
    intro: row.getString(row.getColumnIndex('intro')),
    archaeology: row.getString(row.getColumnIndex('archaeology')),
    events: row.getString(row.getColumnIndex('events')),
    poems: poemsRaw,
    poemList: parsePoems(poemsRaw),
    tourism: row.getString(row.getColumnIndex('tourism')),
    images: images
  };
}
