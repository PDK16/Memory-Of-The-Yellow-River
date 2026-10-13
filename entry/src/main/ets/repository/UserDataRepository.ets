import { relationalStore } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Favorite, FavoriteWithSite } from '../model/Favorite';
import { Note } from '../model/Note';
import { Tag } from '../model/Tag';
import { Site, siteFromRow } from '../model/Site';
import { SyncHolder } from './DbHelper';

const TAG = 'UserDataRepo';
const LOCAL_USER = 'local';

export interface LocalSyncBinding {
  tagName: string;
  siteId: number;
}

export interface LocalSyncSnapshot {
  siteIds: number[];
  tagNames: string[];
  bindings: LocalSyncBinding[];
}

export class UserDataRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async addFavorite(siteId: number): Promise<FavoriteWithSite> {
    const now: number = Date.now();
    const bucket: relationalStore.ValuesBucket = {
      'site_id': siteId,
      'user_id': LOCAL_USER,
      'created_at': now,
      'updated_at': now
    };
    try {
      await this.store.insert('favorites', bucket,
        relationalStore.ConflictResolution.ON_CONFLICT_IGNORE);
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
    try {
      const predicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates('favorites');
      predicates.equalTo('site_id', siteId).and().equalTo('user_id', LOCAL_USER);
      await this.store.delete(predicates);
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
      "WHERE f.user_id = 'local' ORDER BY f.created_at DESC";
    return this.queryFavoritesBySql(sql, []);
  }

  async listTagsByFavorite(favoriteId: number): Promise<Tag[]> {
    const sql: string = 'SELECT t.id, t.name, t.is_preset FROM tags t ' +
      'JOIN site_tags st ON st.tag_id = t.id WHERE st.favorite_id = ? ORDER BY t.id';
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
      'ORDER BY is_preset DESC, id ASC';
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
    const bucket: relationalStore.ValuesBucket = {
      'name': trimmed,
      'is_preset': 0
    };
    await this.store.insert('tags', bucket,
      relationalStore.ConflictResolution.ON_CONFLICT_IGNORE);
    SyncHolder.notifyLocalChange();
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('tags');
    predicates.equalTo('name', trimmed);
    const resultSet: relationalStore.ResultSet = await this.store.query(predicates);
    try {
      if (resultSet.goToNextRow()) {
        return tagFromRow(resultSet);
      }
      throw new Error('addTag readback failed');
    } finally {
      resultSet.close();
    }
  }

  async bindTagToFavorite(favoriteId: number, tagId: number): Promise<void> {
    const sql: string = 'INSERT OR IGNORE INTO site_tags(favorite_id, tag_id) VALUES (?, ?)';
    await this.safeExecuteSql(sql, [favoriteId, tagId]);
    SyncHolder.notifyLocalChange();
  }

  async unbindTagFromFavorite(favoriteId: number, tagId: number): Promise<void> {
    const predicates: relationalStore.RdbPredicates =
      new relationalStore.RdbPredicates('site_tags');
    predicates.equalTo('favorite_id', favoriteId).and().equalTo('tag_id', tagId);
    await this.store.delete(predicates);
    SyncHolder.notifyLocalChange();
  }

  async renameTag(tagId: number, newName: string): Promise<void> {
    const trimmed: string = newName.trim();
    if (trimmed === '') {
      throw new Error('renameTag: empty name');
    }
    const bucket: relationalStore.ValuesBucket = {
      'name': trimmed
    };
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('tags');
    predicates.equalTo('id', tagId);
    await this.store.update(bucket, predicates);
    SyncHolder.notifyLocalChange();
  }

  async deleteTag(tagId: number): Promise<void> {
    const bindingPredicates: relationalStore.RdbPredicates =
      new relationalStore.RdbPredicates('site_tags');
    bindingPredicates.equalTo('tag_id', tagId);
    await this.store.delete(bindingPredicates);
    const tagPredicates: relationalStore.RdbPredicates =
      new relationalStore.RdbPredicates('tags');
    tagPredicates.equalTo('id', tagId);
    await this.store.delete(tagPredicates);
    SyncHolder.notifyLocalChange();
  }

  async listFavoritesByTag(tagId: number): Promise<FavoriteWithSite[]> {
    const sql: string = 'SELECT f.id AS fav_id, f.site_id, f.user_id, f.created_at, ' +
      'f.updated_at, s.id AS s_id FROM favorites f ' +
      'JOIN site_tags st ON st.favorite_id = f.id ' +
      'JOIN sites s ON s.id = f.site_id ' +
      "WHERE st.tag_id = ? AND f.user_id = 'local' ORDER BY f.created_at DESC";
    return this.queryFavoritesBySql(sql, [tagId]);
  }

  /** 构建本地收藏/标签快照，用于上传云端同步。 */
  async buildSyncSnapshot(): Promise<LocalSyncSnapshot> {
    const favorites: FavoriteWithSite[] = await this.listFavorites();
    const siteIds: number[] = [];
    const bindings: LocalSyncBinding[] = [];
    const tagNames: string[] = [];
    for (let i = 0; i < favorites.length; i++) {
      siteIds.push(favorites[i].favorite.siteId);
      const favTags: Tag[] = await this.listTagsByFavorite(favorites[i].favorite.id);
      for (let j = 0; j < favTags.length; j++) {
        bindings.push({ tagName: favTags[j].name, siteId: favorites[i].favorite.siteId });
        if (tagNames.indexOf(favTags[j].name) < 0) {
          tagNames.push(favTags[j].name);
        }
      }
    }
    // 未绑定遗址的标签也纳入快照，避免空标签丢失
    const allTags: Tag[] = await this.listTags();
    for (let i = 0; i < allTags.length; i++) {
      if (tagNames.indexOf(allTags[i].name) < 0) {
        tagNames.push(allTags[i].name);
      }
    }
    const snapshot: LocalSyncSnapshot = { siteIds: siteIds, tagNames: tagNames, bindings: bindings };
    return snapshot;
  }

  /** 将云端快照覆盖应用到本地（先清空收藏/绑定/自定义标签，再重建）。 */
  async applyCloudSnapshot(siteIds: number[], tagNames: string[],
    bindings: LocalSyncBinding[]): Promise<void> {
    // 1. 清空本地数据（保留预设标签行本身，绑定关系全部清除）
    await this.safeExecuteSql('DELETE FROM site_tags', []);
    await this.safeExecuteSql('DELETE FROM tags WHERE is_preset = 0', []);
    await this.safeExecuteSql("DELETE FROM favorites WHERE user_id = 'local'", []);
    // 2. 重建收藏
    for (let i = 0; i < siteIds.length; i++) {
      try {
        await this.addFavorite(siteIds[i]);
      } catch (error) {
        // 遗址可能不在本地语料中，跳过
        hilog.warn(0x0000, TAG, 'apply favorite %{}d skipped', siteIds[i]);
      }
    }
    // 3. 重建标签（预设标签已存在时 INSERT OR IGNORE 自动复用）
    for (let i = 0; i < tagNames.length; i++) {
      if (tagNames[i].trim() !== '') {
        await this.addTag(tagNames[i].trim());
      }
    }
    // 4. 重建绑定
    for (let i = 0; i < bindings.length; i++) {
      const binding: LocalSyncBinding = bindings[i];
      const found: FavoriteWithSite | undefined = await this.getFavoriteBySite(binding.siteId);
      if (found === undefined) {
        continue;
      }
      const boundTags: Tag[] = await this.listTagsByFavorite(found.favorite.id);
      let exists = false;
      for (let j = 0; j < boundTags.length; j++) {
        if (boundTags[j].name === binding.tagName) {
          exists = true;
        }
      }
      if (!exists) {
        const tag: Tag = await this.addTag(binding.tagName);
        await this.bindTagToFavorite(found.favorite.id, tag.id);
      }
    }
  }

  private async queryFavoriteBySite(siteId: number): Promise<FavoriteWithSite | undefined> {
    const sql: string = 'SELECT f.id AS fav_id, f.site_id, f.user_id, f.created_at, ' +
      'f.updated_at, s.id AS s_id FROM favorites f JOIN sites s ON s.id = f.site_id ' +
      "WHERE f.site_id = ? AND f.user_id = 'local'";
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
