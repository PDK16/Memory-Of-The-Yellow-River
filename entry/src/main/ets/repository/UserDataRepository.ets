import { relationalStore } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Favorite, FavoriteWithSite } from '../model/Favorite';
import { Note } from '../model/Note';
import { Tag } from '../model/Tag';
import { Site, siteFromRow } from '../model/Site';
import { SyncFavoriteRecord, SyncLooseTagRecord } from '../model/SyncRecords';
import { SyncHolder } from './DbHelper';

const TAG = 'UserDataRepo';
const LOCAL_USER = 'local';

export class UserDataRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async addFavorite(siteId: number): Promise<FavoriteWithSite> {
    const now: number = Date.now();
    // 软删除复活 + 新增一体（UNIQUE(site_id, user_id) 冲突时清除墓碑）
    const sql: string = `INSERT INTO favorites(site_id, user_id, created_at, updated_at, deleted)
      VALUES(?, 'local', ?, ?, 0)
      ON CONFLICT(site_id, user_id) DO UPDATE SET deleted = 0, updated_at = excluded.updated_at`;
    try {
      await this.store.executeSql(sql, [siteId, now, now]);
    } catch (error) {
      hilog.error(0x0000, TAG, 'addFavorite failed: %{public}s', JSON.stringify(error));
      throw new Error('addFavorite failed');
    }
    const found: FavoriteWithSite | undefined = await this.queryFavoriteBySite(siteId);
    if (found === undefined) {
      throw new Error('addFavorite readback failed');
    }
    SyncHolder.notifyLocalChange();
    return found;
  }

  async removeFavorite(siteId: number): Promise<void> {
    const now: number = Date.now();
    try {
      const rows: relationalStore.ResultSet = await this.safeQuerySql(
        "SELECT id FROM favorites WHERE site_id = ? AND user_id = 'local'", [siteId]);
      let favoriteId: number = -1;
      try {
        if (rows.goToNextRow()) {
          favoriteId = rows.getLong(rows.getColumnIndex('id'));
        }
      } finally {
        rows.close();
      }
      if (favoriteId >= 0) {
        // 软删除墓碑 + 清除绑定（与服务端删除语义一致）
        await this.store.executeSql('DELETE FROM site_tags WHERE favorite_id = ?', [favoriteId]);
        await this.store.executeSql(
          'UPDATE favorites SET deleted = 1, updated_at = ? WHERE id = ?', [now, favoriteId]);
      }
      SyncHolder.notifyLocalChange();
    } catch (error) {
      hilog.error(0x0000, TAG, 'removeFavorite failed: %{public}s', JSON.stringify(error));
    }
  }

  async isFavorite(siteId: number): Promise<boolean> {
    const found: FavoriteWithSite | undefined = await this.queryFavoriteBySite(siteId);
    return found !== undefined;
  }

  async getFavoriteBySite(siteId: number): Promise<FavoriteWithSite | undefined> {
    return this.queryFavoriteBySite(siteId);
  }

  async listFavorites(): Promise<FavoriteWithSite[]> {
    const sql: string = 'SELECT f.id AS fav_id, f.site_id, f.user_id, f.created_at, ' +
      'f.updated_at, s.id AS s_id FROM favorites f JOIN sites s ON s.id = f.site_id ' +
      "WHERE f.user_id = 'local' AND f.deleted = 0 ORDER BY f.created_at DESC";
    return this.queryFavoritesBySql(sql, []);
  }

  async listTagsByFavorite(favoriteId: number): Promise<Tag[]> {
    const sql: string = 'SELECT t.id, t.name, t.is_preset FROM tags t ' +
      'JOIN site_tags st ON st.tag_id = t.id ' +
      'WHERE st.favorite_id = ? AND t.deleted = 0 ORDER BY t.id';
    const resultSet: relationalStore.ResultSet = await this.safeQuerySql(sql, [favoriteId]);
    const tags: Tag[] = [];
    try {
      while (resultSet.goToNextRow()) {
        tags.push(tagFromRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return tags;
  }

  async addNote(siteId: number, content: string): Promise<Note> {
    const now: number = Date.now();
    const bucket: relationalStore.ValuesBucket = {
      'site_id': siteId,
      'content': content,
      'created_at': now,
      'updated_at': now
    };
    const rowId: number = await this.store.insert('notes', bucket);
    SyncHolder.notifyLocalChange();
    return {
      id: rowId,
      siteId: siteId,
      content: content,
      createdAt: now,
      updatedAt: now
    };
  }

  async updateNote(noteId: number, content: string): Promise<void> {
    const bucket: relationalStore.ValuesBucket = {
      'content': content,
      'updated_at': Date.now()
    };
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', noteId);
    await this.store.update(bucket, predicates);
    SyncHolder.notifyLocalChange();
  }

  async deleteNote(noteId: number): Promise<void> {
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('id', noteId);
    await this.store.delete(predicates);
    SyncHolder.notifyLocalChange();
  }

  async listNotesBySite(siteId: number): Promise<Note[]> {
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('notes');
    predicates.equalTo('site_id', siteId).orderByDesc('created_at');
    const resultSet: relationalStore.ResultSet = await this.store.query(predicates);
    const notes: Note[] = [];
    try {
      while (resultSet.goToNextRow()) {
        notes.push(noteFromRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return notes;
  }

  async listTags(): Promise<Tag[]> {
    const sql: string = 'SELECT id, name, is_preset FROM tags ' +
      'WHERE deleted = 0 ORDER BY is_preset DESC, id ASC';
    const resultSet: relationalStore.ResultSet = await this.safeQuerySql(sql, []);
    const tags: Tag[] = [];
    try {
      while (resultSet.goToNextRow()) {
        tags.push(tagFromRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return tags;
  }

  async addTag(name: string): Promise<Tag> {
    const trimmed: string = name.trim();
    if (trimmed === '') {
      throw new Error('addTag: empty name');
    }
    const now: number = Date.now();
    const bucket: relationalStore.ValuesBucket = {
      'name': trimmed,
      'is_preset': 0,
      'updated_at': now,
      'deleted': 0
    };
    try {
      await this.store.insert('tags', bucket, relationalStore.ConflictResolution.ON_CONFLICT_IGNORE);
    } catch (error) {
      hilog.error(0x0000, TAG, 'addTag failed: %{public}s', JSON.stringify(error));
      throw new Error('addTag failed');
    }
    // 已存在（含软删除墓碑）时复活
    const rows: relationalStore.ResultSet = await this.safeQuerySql(
      'SELECT id, deleted FROM tags WHERE name = ?', [trimmed]);
    let tagId: number = -1;
    let deleted: number = 0;
    try {
      if (rows.goToNextRow()) {
        tagId = rows.getLong(rows.getColumnIndex('id'));
        deleted = rows.getLong(rows.getColumnIndex('deleted'));
      }
    } finally {
      rows.close();
    }
    if (tagId >= 0 && deleted === 1) {
      await this.store.executeSql(
        'UPDATE tags SET deleted = 0, updated_at = ? WHERE id = ?', [now, tagId]);
    }
    SyncHolder.notifyLocalChange();
    const tag: Tag | undefined = await this.findTagByName(trimmed);
    if (tag === undefined) {
      throw new Error('addTag readback failed');
    }
    return tag;
  }

  async bindTagToFavorite(favoriteId: number, tagId: number): Promise<void> {
    const sql: string = 'INSERT OR IGNORE INTO site_tags(favorite_id, tag_id) VALUES (?, ?)';
    await this.safeExecuteSql(sql, [favoriteId, tagId]);
    await this.touchFavorite(favoriteId);
    SyncHolder.notifyLocalChange();
  }

  async unbindTagFromFavorite(favoriteId: number, tagId: number): Promise<void> {
    const predicates: relationalStore.RdbPredicates =
      new relationalStore.RdbPredicates('site_tags');
    predicates.equalTo('favorite_id', favoriteId).and().equalTo('tag_id', tagId);
    await this.store.delete(predicates);
    await this.touchFavorite(favoriteId);
    SyncHolder.notifyLocalChange();
  }

  async renameTag(tagId: number, newName: string): Promise<void> {
    const trimmed: string = newName.trim();
    if (trimmed === '') {
      throw new Error('renameTag: empty name');
    }
    const now: number = Date.now();
    const bucket: relationalStore.ValuesBucket = {
      'name': trimmed,
      'updated_at': now
    };
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('tags');
    predicates.equalTo('id', tagId);
    await this.store.update(bucket, predicates);
    // 绑定该标签的收藏记录内嵌标签列表变化，需提升其 updated_at 以便 LWW 推送
    await this.safeExecuteSql(
      'UPDATE favorites SET updated_at = ? WHERE id IN ' +
      '(SELECT favorite_id FROM site_tags WHERE tag_id = ?)', [now, tagId]);
    SyncHolder.notifyLocalChange();
  }

  async deleteTag(tagId: number): Promise<void> {
    const now: number = Date.now();
    // 受影响收藏的标签列表变化，先提升其 updated_at
    await this.safeExecuteSql(
      'UPDATE favorites SET updated_at = ? WHERE id IN ' +
      '(SELECT favorite_id FROM site_tags WHERE tag_id = ?)', [now, tagId]);
    const bindingPredicates: relationalStore.RdbPredicates =
      new relationalStore.RdbPredicates('site_tags');
    bindingPredicates.equalTo('tag_id', tagId);
    await this.store.delete(bindingPredicates);
    // 软删除墓碑（独立标签的删除通过墓碑同步到云端）
    await this.safeExecuteSql(
      'UPDATE tags SET deleted = 1, updated_at = ? WHERE id = ?', [now, tagId]);
    SyncHolder.notifyLocalChange();
  }

  async listFavoritesByTag(tagId: number): Promise<FavoriteWithSite[]> {
    const sql: string = 'SELECT f.id AS fav_id, f.site_id, f.user_id, f.created_at, ' +
      'f.updated_at, s.id AS s_id FROM favorites f ' +
      'JOIN site_tags st ON st.favorite_id = f.id ' +
      'JOIN sites s ON s.id = f.site_id ' +
      "WHERE st.tag_id = ? AND f.user_id = 'local' AND f.deleted = 0 ORDER BY f.created_at DESC";
    return this.queryFavoritesBySql(sql, [tagId]);
  }

  /** 构建本地收藏同步记录（含删除墓碑与内嵌标签），用于 LWW 推送。 */
  async buildFavoriteRecords(): Promise<SyncFavoriteRecord[]> {
    const sql: string = "SELECT id, site_id, created_at, updated_at, deleted FROM favorites " +
      "WHERE user_id = 'local' ORDER BY site_id";
    const rows: relationalStore.ResultSet = await this.safeQuerySql(sql, []);
    const records: SyncFavoriteRecord[] = [];
    try {
      while (rows.goToNextRow()) {
        const favoriteId: number = rows.getLong(rows.getColumnIndex('id'));
        const tags: string[] = await this.tagNamesByFavorite(favoriteId);
        const record: SyncFavoriteRecord = {
          siteId: rows.getLong(rows.getColumnIndex('site_id')),
          createdAtMs: rows.getLong(rows.getColumnIndex('created_at')),
          updatedAtMs: rows.getLong(rows.getColumnIndex('updated_at')),
          deleted: rows.getLong(rows.getColumnIndex('deleted')) === 1,
          tags: tags
        };
        records.push(record);
      }
    } finally {
      rows.close();
    }
    return records;
  }

  /** 构建未绑定任何收藏的独立标签记录（含墓碑），用于 LWW 推送。 */
  async buildLooseTagRecords(): Promise<SyncLooseTagRecord[]> {
    const sql: string = 'SELECT name, updated_at, deleted FROM tags ' +
      'WHERE is_preset = 0 AND id NOT IN (SELECT DISTINCT tag_id FROM site_tags)';
    const rows: relationalStore.ResultSet = await this.safeQuerySql(sql, []);
    const records: SyncLooseTagRecord[] = [];
    try {
      while (rows.goToNextRow()) {
        const record: SyncLooseTagRecord = {
          name: rows.getString(rows.getColumnIndex('name')),
          updatedAtMs: rows.getLong(rows.getColumnIndex('updated_at')),
          deleted: rows.getLong(rows.getColumnIndex('deleted')) === 1
        };
        records.push(record);
      }
    } finally {
      rows.close();
    }
    return records;
  }

  /** 云端收藏记录合并到本地（记录级 LWW：云端 updated_at 更新者胜）。 */
  async mergeCloudFavorites(records: SyncFavoriteRecord[]): Promise<void> {
    for (let i = 0; i < records.length; i++) {
      const record: SyncFavoriteRecord = records[i];
      const rows: relationalStore.ResultSet = await this.safeQuerySql(
        "SELECT id, updated_at FROM favorites WHERE site_id = ? AND user_id = 'local'",
        [record.siteId]);
      let favoriteId: number = -1;
      let localUpdated: number = 0;
      try {
        if (rows.goToNextRow()) {
          favoriteId = rows.getLong(rows.getColumnIndex('id'));
          localUpdated = rows.getLong(rows.getColumnIndex('updated_at'));
        }
      } finally {
        rows.close();
      }
      if (favoriteId < 0) {
        if (record.deleted) {
          continue; // 未知站点的墓碑，无需落地
        }
        const bucket: relationalStore.ValuesBucket = {
          'site_id': record.siteId,
          'user_id': LOCAL_USER,
          'created_at': record.createdAtMs > 0 ? record.createdAtMs : Date.now(),
          'updated_at': record.updatedAtMs,
          'deleted': 0
        };
        const rowId: number = await this.store.insert('favorites', bucket);
        await this.rebuildFavoriteTags(rowId, record.tags, record.updatedAtMs);
        continue;
      }
      if (record.updatedAtMs > localUpdated) {
        await this.store.executeSql(
          'UPDATE favorites SET updated_at = ?, deleted = ? WHERE id = ?',
          [record.updatedAtMs, record.deleted ? 1 : 0, favoriteId]);
        if (!record.deleted) {
          await this.rebuildFavoriteTags(favoriteId, record.tags, record.updatedAtMs);
        } else {
          await this.store.executeSql('DELETE FROM site_tags WHERE favorite_id = ?', [favoriteId]);
        }
      }
    }
  }

  /** 云端独立标签记录合并到本地（仅作用于未绑定的本地标签）。 */
  async mergeCloudLooseTags(records: SyncLooseTagRecord[]): Promise<void> {
    for (let i = 0; i < records.length; i++) {
      const record: SyncLooseTagRecord = records[i];
      const name: string = record.name.trim();
      if (name === '') {
        continue;
      }
      const rows: relationalStore.ResultSet = await this.safeQuerySql(
        'SELECT id, updated_at, deleted FROM tags WHERE name = ?', [name]);
      let tagId: number = -1;
      let localUpdated: number = 0;
      try {
        if (rows.goToNextRow()) {
          tagId = rows.getLong(rows.getColumnIndex('id'));
          localUpdated = rows.getLong(rows.getColumnIndex('updated_at'));
        }
      } finally {
        rows.close();
      }
      if (tagId < 0) {
        if (record.deleted) {
          continue;
        }
        const bucket: relationalStore.ValuesBucket = {
          'name': name,
          'is_preset': 0,
          'updated_at': record.updatedAtMs,
          'deleted': 0
        };
        await this.store.insert('tags', bucket, relationalStore.ConflictResolution.ON_CONFLICT_IGNORE);
        continue;
      }
      // 绑定中的标签跟随收藏记录同步，独立标签记录不覆盖
      const boundRows: relationalStore.ResultSet = await this.safeQuerySql(
        'SELECT COUNT(*) AS c FROM site_tags WHERE tag_id = ?', [tagId]);
      let boundCount: number = 0;
      try {
        if (boundRows.goToNextRow()) {
          boundCount = boundRows.getLong(boundRows.getColumnIndex('c'));
        }
      } finally {
        boundRows.close();
      }
      if (boundCount > 0) {
        continue;
      }
      if (record.updatedAtMs > localUpdated) {
        await this.store.executeSql('UPDATE tags SET deleted = ?, updated_at = ? WHERE id = ?',
          [record.deleted ? 1 : 0, record.updatedAtMs, tagId]);
      }
    }
  }

  private async touchFavorite(favoriteId: number): Promise<void> {
    try {
      await this.store.executeSql(
        'UPDATE favorites SET updated_at = ? WHERE id = ?', [Date.now(), favoriteId]);
    } catch (error) {
      hilog.warn(0x0000, TAG, 'touchFavorite failed: %{public}s', JSON.stringify(error));
    }
  }

  private async findTagByName(name: string): Promise<Tag | undefined> {
    const rows: relationalStore.ResultSet = await this.safeQuerySql(
      'SELECT id, name, is_preset, deleted FROM tags WHERE name = ?', [name]);
    try {
      if (rows.goToNextRow()) {
        if (rows.getLong(rows.getColumnIndex('deleted')) === 1) {
          return undefined;
        }
        return tagFromRow(rows);
      }
      return undefined;
    } finally {
      rows.close();
    }
  }

  private async tagNamesByFavorite(favoriteId: number): Promise<string[]> {
    const sql: string = 'SELECT t.name FROM tags t JOIN site_tags st ON st.tag_id = t.id ' +
      'WHERE st.favorite_id = ? AND t.deleted = 0 ORDER BY t.id';
    const rows: relationalStore.ResultSet = await this.safeQuerySql(sql, [favoriteId]);
    const names: string[] = [];
    try {
      while (rows.goToNextRow()) {
        names.push(rows.getString(rows.getColumnIndex('name')));
      }
    } finally {
      rows.close();
    }
    return names;
  }

  /** 确保标签行存在（软删除的复活），返回标签 id。 */
  private async ensureTagRow(name: string, ts: number): Promise<number> {
    const rows: relationalStore.ResultSet = await this.safeQuerySql(
      'SELECT id, deleted FROM tags WHERE name = ?', [name]);
    let tagId: number = -1;
    let deleted: number = 0;
    try {
      if (rows.goToNextRow()) {
        tagId = rows.getLong(rows.getColumnIndex('id'));
        deleted = rows.getLong(rows.getColumnIndex('deleted'));
      }
    } finally {
      rows.close();
    }
    if (tagId >= 0) {
      if (deleted === 1) {
        await this.store.executeSql(
          'UPDATE tags SET deleted = 0, updated_at = ? WHERE id = ?', [ts, tagId]);
      }
      return tagId;
    }
    const bucket: relationalStore.ValuesBucket = {
      'name': name,
      'is_preset': 0,
      'updated_at': ts,
      'deleted': 0
    };
    const rowId: number = await this.store.insert('tags', bucket);
    return rowId;
  }

  /** 按云端记录重建某收藏的标签绑定（移除多余、补齐缺失）。 */
  private async rebuildFavoriteTags(favoriteId: number, tagNames: string[],
    ts: number): Promise<void> {
    const current: string[] = await this.tagNamesByFavorite(favoriteId);
    for (let i = 0; i < current.length; i++) {
      if (tagNames.indexOf(current[i]) < 0) {
        await this.safeExecuteSql(
          'DELETE FROM site_tags WHERE favorite_id = ? AND tag_id = ' +
          '(SELECT id FROM tags WHERE name = ?)', [favoriteId, current[i]]);
      }
    }
    for (let i = 0; i < tagNames.length; i++) {
      const name: string = tagNames[i].trim();
      if (name === '' || tagNames.indexOf(name) < i) {
        continue;
      }
      const tagId: number = await this.ensureTagRow(name, ts);
      await this.safeExecuteSql(
        'INSERT OR IGNORE INTO site_tags(favorite_id, tag_id) VALUES (?, ?)',
        [favoriteId, tagId]);
    }
  }

  private async queryFavoriteBySite(siteId: number): Promise<FavoriteWithSite | undefined> {
    const sql: string = 'SELECT f.id AS fav_id, f.site_id, f.user_id, f.created_at, ' +
      'f.updated_at, s.id AS s_id FROM favorites f JOIN sites s ON s.id = f.site_id ' +
      "WHERE f.site_id = ? AND f.user_id = 'local' AND f.deleted = 0";
    const list: FavoriteWithSite[] = await this.queryFavoritesBySql(sql, [siteId]);
    if (list.length === 0) {
      return undefined;
    }
    return list[0];
  }

  private async queryFavoritesBySql(sql: string,
    args: Array<relationalStore.ValueType>): Promise<FavoriteWithSite[]> {
    const resultSet: relationalStore.ResultSet = await this.safeQuerySql(sql, args);
    const result: FavoriteWithSite[] = [];
    try {
      while (resultSet.goToNextRow()) {
        const favorite: Favorite = {
          id: resultSet.getLong(resultSet.getColumnIndex('fav_id')),
          siteId: resultSet.getLong(resultSet.getColumnIndex('site_id')),
          userId: resultSet.getString(resultSet.getColumnIndex('user_id')),
          createdAt: resultSet.getLong(resultSet.getColumnIndex('created_at')),
          updatedAt: resultSet.getLong(resultSet.getColumnIndex('updated_at'))
        };
        const siteRow: relationalStore.ResultSet | undefined =
          await this.querySiteRow(favorite.siteId);
        if (siteRow !== undefined) {
          result.push({ favorite: favorite, site: siteFromRow(siteRow) });
          siteRow.close();
        }
      }
    } finally {
      resultSet.close();
    }
    return result;
  }

  private async querySiteRow(siteId: number): Promise<relationalStore.ResultSet | undefined> {
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('sites');
    predicates.equalTo('id', siteId);
    const resultSet: relationalStore.ResultSet = await this.store.query(predicates);
    if (resultSet.goToNextRow()) {
      return resultSet;
    }
    resultSet.close();
    return undefined;
  }

  private async safeQuerySql(sql: string,
    args: Array<relationalStore.ValueType>): Promise<relationalStore.ResultSet> {
    try {
      return await this.store.querySql(sql, args);
    } catch (error) {
      hilog.error(0x0000, TAG, 'querySql failed: %{public}s', JSON.stringify(error));
      throw new Error('querySql failed');
    }
  }

  private async safeExecuteSql(sql: string,
    args: Array<relationalStore.ValueType>): Promise<void> {
    try {
      await this.store.executeSql(sql, args);
    } catch (error) {
      hilog.error(0x0000, TAG, 'executeSql failed: %{public}s', JSON.stringify(error));
      throw new Error('executeSql failed');
    }
  }
}

function tagFromRow(row: relationalStore.ResultSet): Tag {
  return {
    id: row.getLong(row.getColumnIndex('id')),
    name: row.getString(row.getColumnIndex('name')),
    isPreset: row.getLong(row.getColumnIndex('is_preset')) === 1
  };
}

function noteFromRow(row: relationalStore.ResultSet): Note {
  return {
    id: row.getLong(row.getColumnIndex('id')),
    siteId: row.getLong(row.getColumnIndex('site_id')),
    content: row.getString(row.getColumnIndex('content')),
    createdAt: row.getLong(row.getColumnIndex('created_at')),
    updatedAt: row.getLong(row.getColumnIndex('updated_at'))
  };
}
