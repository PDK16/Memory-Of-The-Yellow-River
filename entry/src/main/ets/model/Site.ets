import { relationalStore } from '@kit.ArkData';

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
  tourism: string;
  images: string[];
}

export function siteFromRow(row: relationalStore.ResultSet): Site {
  const imagesRaw: string = row.getString(row.getColumnIndex('images'));
  const images: string[] = imagesRaw === '' ? [] : imagesRaw.split(',').filter((s: string) => s !== '');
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
    poems: row.getString(row.getColumnIndex('poems')),
    tourism: row.getString(row.getColumnIndex('tourism')),
    images: images
  };
}
