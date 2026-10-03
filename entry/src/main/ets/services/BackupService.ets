import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'BackupService';
const BACKUP_VERSION = 1;
const USER_TABLES: string[] =
  ['favorites', 'notes', 'tags', 'site_tags', 'themes', 'theme_sites'];

export interface FavoriteRow {
  id: number;
  site_id: number;
  user_id: string;
  created_at: number;
  updated_at: number;
}

export interface NoteRow {
  id: number;
  site_id: number;
  content: string;
  created_at: number;
  updated_at: number;
}

export interface TagRow {
  id: number;
  name: string;
  is_preset: number;
}

export interface SiteTagRow {
  favorite_id: number;
  tag_id: number;
}

export interface ThemeRow {
  id: number;
  name: string;
  desc: string;
  created_at: number;
}

export interface ThemeSiteRow {
  theme_id: number;
  site_id: number;
}

export interface BackupPayload {
  version: number;
  exportedAt: number;
  favorites: FavoriteRow[];
  notes: NoteRow[];
  tags: TagRow[];
  site_tags: SiteTagRow[];
  themes: ThemeRow[];
  theme_sites: ThemeSiteRow[];
}

export class BackupService {
  private store: relationalStore.RdbStore;
  private context: common.Context;

  constructor(store: relationalStore.RdbStore, context: common.Context) {
    this.store = store;
    this.context = context;
  }

  async exportAll(): Promise<string> {
    const dir: string = this.context.filesDir + '/backup';
    try {
      if (!fileIo.accessSync(dir)) {
        fileIo.mkdirSync(dir, true);
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'ensure backup dir: %{public}s', JSON.stringify(error));
    }
    const payload: BackupPayload = {
      version: BACKUP_VERSION,
      exportedAt: Date.now(),
      favorites: await this.dumpFavorites(),
      notes: await this.dumpNotes(),
      tags: await this.dumpTags(),
      site_tags: await this.dumpSiteTags(),
      themes: await this.dumpThemes(),
      theme_sites: await this.dumpThemeSites()
    };
    const path: string = `${dir}/backup_${payload.exportedAt}.json`;
    const file: fileIo.File = fileIo.openSync(path,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, JSON.stringify(payload));
    } finally {
      fileIo.closeSync(file);
    }
    hilog.info(0x0000, TAG, 'exported to %{public}s', path);
    return path;
  }

  async importAll(path: string): Promise<void> {
    let exists = false;
    try {
      exists = fileIo.accessSync(path);
    } catch (error) {
      exists = false;
    }
    if (!exists) {
      throw new Error(`backup file not found: ${path}`);
    }
    const text: string = await fileIo.readText(path);
    const payload: BackupPayload = JSON.parse(text) as BackupPayload;
    if (!Array.isArray(payload.favorites) || !Array.isArray(payload.notes) ||
      !Array.isArray(payload.tags) || !Array.isArray(payload.site_tags) ||
      !Array.isArray(payload.themes) || !Array.isArray(payload.theme_sites)) {
      throw new Error('invalid backup payload');
    }
    this.store.beginTransaction();
    try {
      for (let i = 0; i < USER_TABLES.length; i++) {
        await this.store.executeSql(`DELETE FROM ${USER_TABLES[i]}`);
      }
      await this.insertFavorites(payload.favorites);
      await this.insertNotes(payload.notes);
      await this.insertTags(payload.tags);
      await this.insertSiteTags(payload.site_tags);
      await this.insertThemes(payload.themes);
      await this.insertThemeSites(payload.theme_sites);
      this.store.commit();
      hilog.info(0x0000, TAG, 'imported from %{public}s', path);
    } catch (error) {
      this.store.rollBack();
      hilog.error(0x0000, TAG, 'import rolled back: %{public}s', JSON.stringify(error));
      throw new Error('importAll failed');
    }
  }

  private async queryRows(sql: string): Promise<relationalStore.ResultSet> {
    return this.store.querySql(sql, []);
  }

  private async dumpFavorites(): Promise<FavoriteRow[]> {
    const rs: relationalStore.ResultSet =
      await this.queryRows('SELECT id, site_id, user_id, created_at, updated_at FROM favorites');
    const rows: FavoriteRow[] = [];
    try {
      while (rs.goToNextRow()) {
        rows.push({
          id: rs.getLong(rs.getColumnIndex('id')),
          site_id: rs.getLong(rs.getColumnIndex('site_id')),
          user_id: rs.getString(rs.getColumnIndex('user_id')),
          created_at: rs.getLong(rs.getColumnIndex('created_at')),
          updated_at: rs.getLong(rs.getColumnIndex('updated_at'))
        });
      }
    } finally {
      rs.close();
    }
    return rows;
  }

  private async dumpNotes(): Promise<NoteRow[]> {
    const rs: relationalStore.ResultSet =
      await this.queryRows('SELECT id, site_id, content, created_at, updated_at FROM notes');
    const rows: NoteRow[] = [];
    try {
      while (rs.goToNextRow()) {
        rows.push({
          id: rs.getLong(rs.getColumnIndex('id')),
          site_id: rs.getLong(rs.getColumnIndex('site_id')),
          content: rs.getString(rs.getColumnIndex('content')),
          created_at: rs.getLong(rs.getColumnIndex('created_at')),
          updated_at: rs.getLong(rs.getColumnIndex('updated_at'))
        });
      }
    } finally {
      rs.close();
    }
    return rows;
  }

  private async dumpTags(): Promise<TagRow[]> {
    const rs: relationalStore.ResultSet =
      await this.queryRows('SELECT id, name, is_preset FROM tags');
    const rows: TagRow[] = [];
    try {
      while (rs.goToNextRow()) {
        const presetIdx: number = rs.getColumnIndex('is_preset');
        rows.push({
          id: rs.getLong(rs.getColumnIndex('id')),
          name: rs.getString(rs.getColumnIndex('name')),
          is_preset: rs.isColumnNull(presetIdx) ? 0 : rs.getLong(presetIdx)
        });
      }
    } finally {
      rs.close();
    }
    return rows;
  }

  private async dumpSiteTags(): Promise<SiteTagRow[]> {
    const rs: relationalStore.ResultSet =
      await this.queryRows('SELECT favorite_id, tag_id FROM site_tags');
    const rows: SiteTagRow[] = [];
    try {
      while (rs.goToNextRow()) {
        rows.push({
          favorite_id: rs.getLong(rs.getColumnIndex('favorite_id')),
          tag_id: rs.getLong(rs.getColumnIndex('tag_id'))
        });
      }
    } finally {
      rs.close();
    }
    return rows;
  }

  private async dumpThemes(): Promise<ThemeRow[]> {
    const rs: relationalStore.ResultSet =
      await this.queryRows('SELECT id, name, "desc", created_at FROM themes');
    const rows: ThemeRow[] = [];
    try {
      while (rs.goToNextRow()) {
        const descIdx: number = rs.getColumnIndex('desc');
        rows.push({
          id: rs.getLong(rs.getColumnIndex('id')),
          name: rs.getString(rs.getColumnIndex('name')),
          desc: rs.isColumnNull(descIdx) ? '' : rs.getString(descIdx),
          created_at: rs.getLong(rs.getColumnIndex('created_at'))
        });
      }
    } finally {
      rs.close();
    }
    return rows;
  }

  private async dumpThemeSites(): Promise<ThemeSiteRow[]> {
    const rs: relationalStore.ResultSet =
      await this.queryRows('SELECT theme_id, site_id FROM theme_sites');
    const rows: ThemeSiteRow[] = [];
    try {
      while (rs.goToNextRow()) {
        rows.push({
          theme_id: rs.getLong(rs.getColumnIndex('theme_id')),
          site_id: rs.getLong(rs.getColumnIndex('site_id'))
        });
      }
    } finally {
      rs.close();
    }
    return rows;
  }

  private async insertFavorites(rows: FavoriteRow[]): Promise<void> {
    for (let i = 0; i < rows.length; i++) {
      const r: FavoriteRow = rows[i];
      const bucket: relationalStore.ValuesBucket = {
        'id': r.id,
        'site_id': r.site_id,
        'user_id': r.user_id,
        'created_at': r.created_at,
        'updated_at': r.updated_at
      };
      await this.store.insert('favorites', bucket);
    }
  }

  private async insertNotes(rows: NoteRow[]): Promise<void> {
    for (let i = 0; i < rows.length; i++) {
      const r: NoteRow = rows[i];
      const bucket: relationalStore.ValuesBucket = {
        'id': r.id,
        'site_id': r.site_id,
        'content': r.content,
        'created_at': r.created_at,
        'updated_at': r.updated_at
      };
      await this.store.insert('notes', bucket);
    }
  }

  private async insertTags(rows: TagRow[]): Promise<void> {
    for (let i = 0; i < rows.length; i++) {
      const r: TagRow = rows[i];
      const bucket: relationalStore.ValuesBucket = {
        'id': r.id,
        'name': r.name,
        'is_preset': r.is_preset
      };
      await this.store.insert('tags', bucket);
    }
  }

  private async insertSiteTags(rows: SiteTagRow[]): Promise<void> {
    for (let i = 0; i < rows.length; i++) {
      const r: SiteTagRow = rows[i];
      const bucket: relationalStore.ValuesBucket = {
        'favorite_id': r.favorite_id,
        'tag_id': r.tag_id
      };
      await this.store.insert('site_tags', bucket);
    }
  }

  private async insertThemes(rows: ThemeRow[]): Promise<void> {
    for (let i = 0; i < rows.length; i++) {
      const r: ThemeRow = rows[i];
      const bucket: relationalStore.ValuesBucket = {
        'id': r.id,
        'name': r.name,
        'desc': r.desc,
        'created_at': r.created_at
      };
      await this.store.insert('themes', bucket);
    }
  }

  private async insertThemeSites(rows: ThemeSiteRow[]): Promise<void> {
    for (let i = 0; i < rows.length; i++) {
      const r: ThemeSiteRow = rows[i];
      const bucket: relationalStore.ValuesBucket = {
        'theme_id': r.theme_id,
        'site_id': r.site_id
      };
      await this.store.insert('theme_sites', bucket);
    }
  }
}
