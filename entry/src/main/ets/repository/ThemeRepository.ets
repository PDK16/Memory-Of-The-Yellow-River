import { relationalStore } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Theme, ThemeGraph, ThemeNode, ThemeEdge } from '../model/Theme';
import { SyncThemeRecord } from '../model/SyncRecords';
import { SyncHolder } from './DbHelper';

const TAG = 'ThemeRepo';

export class ThemeRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async addTheme(name: string, desc: string): Promise<Theme> {
    const trimmed: string = name.trim();
    if (trimmed === '') {
      throw new Error('addTheme: empty name');
    }
    const now: number = Date.now();
    const clientId: string = 'th_' + util.generateRandomUUID(true).replaceAll('-', '');
    const bucket: relationalStore.ValuesBucket = {
      'name': trimmed,
      'desc': desc,
      'created_at': now,
      'client_id': clientId,
      'updated_at': now,
      'deleted': 0
    };
    const rowId: number = await this.store.insert('themes', bucket);
    SyncHolder.notifyLocalChange();
    return {
      id: rowId,
      name: trimmed,
      desc: desc,
      createdAt: now
    };
  }

  async renameTheme(themeId: number, newName: string): Promise<void> {
    const trimmed: string = newName.trim();
    if (trimmed === '') {
      throw new Error('renameTheme: empty name');
    }
    try {
      await this.safeExecuteSql('UPDATE themes SET name = ?, updated_at = ? WHERE id = ?',
        [trimmed, Date.now(), themeId]);
      SyncHolder.notifyLocalChange();
    } catch (error) {
      hilog.error(0x0000, TAG, 'renameTheme failed: %{public}s', JSON.stringify(error));
      throw new Error('renameTheme failed');
    }
  }

  async deleteTheme(themeId: number): Promise<void> {
    try {
      // 软删除墓碑：保留行与绑定，同步层按 updated_at LWW 传播删除
      await this.safeExecuteSql('UPDATE themes SET deleted = 1, updated_at = ? WHERE id = ?',
        [Date.now(), themeId]);
      SyncHolder.notifyLocalChange();
    } catch (error) {
      hilog.error(0x0000, TAG, 'deleteTheme failed: %{public}s', JSON.stringify(error));
      throw new Error('deleteTheme failed');
    }
  }

  async bindSiteToTheme(themeId: number, siteId: number): Promise<void> {
    const sql: string = 'INSERT OR IGNORE INTO theme_sites(theme_id, site_id) VALUES (?, ?)';
    try {
      await this.store.executeSql(sql, [themeId, siteId]);
      await this.touchTheme(themeId);
    } catch (error) {
      hilog.error(0x0000, TAG, 'bindSiteToTheme failed: %{public}s', JSON.stringify(error));
      throw new Error('bindSiteToTheme failed');
    }
  }

  async unbindSiteFromTheme(themeId: number, siteId: number): Promise<void> {
    try {
      const predicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates('theme_sites');
      predicates.equalTo('theme_id', themeId).and().equalTo('site_id', siteId);
      await this.store.delete(predicates);
      await this.touchTheme(themeId);
    } catch (error) {
      hilog.error(0x0000, TAG, 'unbindSiteFromTheme failed: %{public}s', JSON.stringify(error));
      throw new Error('unbindSiteFromTheme failed');
    }
  }

  async getThemeGraph(): Promise<ThemeGraph> {
    const themeSql: string = "SELECT t.id, t.name, COUNT(ts.site_id) AS cnt FROM themes t " +
      'LEFT JOIN theme_sites ts ON ts.theme_id = t.id ' +
      'WHERE t.deleted = 0 GROUP BY t.id, t.name ORDER BY t.id';
    const edgeSql: string = 'SELECT ts.theme_id, ts.site_id FROM theme_sites ts ' +
      'JOIN themes t ON t.id = ts.theme_id WHERE t.deleted = 0 ' +
      'ORDER BY ts.theme_id, ts.site_id';
    const themes: ThemeNode[] = [];
    const edges: ThemeEdge[] = [];
    try {
      const themeRows: relationalStore.ResultSet = await this.store.querySql(themeSql);
      try {
        while (themeRows.goToNextRow()) {
          const node: ThemeNode = {
            id: themeRows.getLong(themeRows.getColumnIndex('id')),
            name: themeRows.getString(themeRows.getColumnIndex('name')),
            count: themeRows.getLong(themeRows.getColumnIndex('cnt'))
          };
          themes.push(node);
        }
      } finally {
        themeRows.close();
      }
      const edgeRows: relationalStore.ResultSet = await this.store.querySql(edgeSql);
      try {
        while (edgeRows.goToNextRow()) {
          const edge: ThemeEdge = {
            themeId: edgeRows.getLong(edgeRows.getColumnIndex('theme_id')),
            siteId: edgeRows.getLong(edgeRows.getColumnIndex('site_id'))
          };
          edges.push(edge);
        }
      } finally {
        edgeRows.close();
      }
    } catch (error) {
      hilog.error(0x0000, TAG, 'getThemeGraph failed: %{public}s', JSON.stringify(error));
      throw new Error('getThemeGraph failed');
    }
    return { themes: themes, edges: edges };
  }

  /** 构建本地图谱主题同步记录（含删除墓碑与内嵌遗址列表），用于 LWW 推送。 */
  async buildThemeRecords(): Promise<SyncThemeRecord[]> {
    const sql: string = 'SELECT id, client_id, name, "desc", updated_at, deleted FROM themes ' +
      'ORDER BY client_id';
    const rows: relationalStore.ResultSet = await this.safeQuerySql(sql, []);
    const records: SyncThemeRecord[] = [];
    try {
      while (rows.goToNextRow()) {
        const themeId: number = rows.getLong(rows.getColumnIndex('id'));
        const clientId: string = rows.getString(rows.getColumnIndex('client_id'));
        if (clientId === null || clientId === '') {
          continue;
        }
        const sites: number[] = await this.siteIdsByTheme(themeId);
        const record: SyncThemeRecord = {
          clientId: clientId,
          name: rows.getString(rows.getColumnIndex('name')),
          desc: rows.getString(rows.getColumnIndex('desc')),
          sites: sites,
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

  /** 云端图谱主题记录合并到本地（记录级 LWW：云端 updated_at 更新者胜）。 */
  async mergeCloudThemes(records: SyncThemeRecord[]): Promise<void> {
    for (let i = 0; i < records.length; i++) {
      const record: SyncThemeRecord = records[i];
      const rows: relationalStore.ResultSet = await this.safeQuerySql(
        'SELECT id, updated_at FROM themes WHERE client_id = ?', [record.clientId]);
      let themeId: number = -1;
      let localUpdated: number = 0;
      try {
        if (rows.goToNextRow()) {
          themeId = rows.getLong(rows.getColumnIndex('id'));
          localUpdated = rows.getLong(rows.getColumnIndex('updated_at'));
        }
      } finally {
        rows.close();
      }
      if (themeId < 0) {
        if (record.deleted) {
          continue; // 未知主题的墓碑，无需落地
        }
        const bucket: relationalStore.ValuesBucket = {
          'name': record.name,
          'desc': record.desc,
          'created_at': record.updatedAtMs > 0 ? record.updatedAtMs : Date.now(),
          'client_id': record.clientId,
          'updated_at': record.updatedAtMs,
          'deleted': 0
        };
        const rowId: number = await this.store.insert('themes', bucket);
        await this.rebuildThemeSites(rowId, record.sites);
        continue;
      }
      if (record.updatedAtMs > localUpdated) {
        await this.safeExecuteSql(
          'UPDATE themes SET name = ?, "desc" = ?, updated_at = ?, deleted = ? WHERE id = ?',
          [record.name, record.desc, record.updatedAtMs, record.deleted ? 1 : 0, themeId]);
        if (!record.deleted) {
          await this.rebuildThemeSites(themeId, record.sites);
        }
      }
    }
  }

  private async touchTheme(themeId: number): Promise<void> {
    try {
      await this.store.executeSql(
        'UPDATE themes SET updated_at = ? WHERE id = ?', [Date.now(), themeId]);
      SyncHolder.notifyLocalChange();
    } catch (error) {
      hilog.warn(0x0000, TAG, 'touchTheme failed: %{public}s', JSON.stringify(error));
    }
  }

  private async siteIdsByTheme(themeId: number): Promise<number[]> {
    const rows: relationalStore.ResultSet = await this.safeQuerySql(
      'SELECT site_id FROM theme_sites WHERE theme_id = ? ORDER BY site_id', [themeId]);
    const ids: number[] = [];
    try {
      while (rows.goToNextRow()) {
        ids.push(rows.getLong(rows.getColumnIndex('site_id')));
      }
    } finally {
      rows.close();
    }
    return ids;
  }

  /** 按云端记录重建主题的遗址绑定（仅接受本地语料中存在的遗址）。 */
  private async rebuildThemeSites(themeId: number, siteIds: number[]): Promise<void> {
    await this.safeExecuteSql('DELETE FROM theme_sites WHERE theme_id = ?', [themeId]);
    for (let i = 0; i < siteIds.length; i++) {
      const siteId: number = siteIds[i];
      if (siteIds.indexOf(siteId) < i || siteId <= 0) {
        continue;
      }
      const rows: relationalStore.ResultSet = await this.safeQuerySql(
        'SELECT COUNT(*) AS c FROM sites WHERE id = ?', [siteId]);
      let count: number = 0;
      try {
        if (rows.goToNextRow()) {
          count = rows.getLong(rows.getColumnIndex('c'));
        }
      } finally {
        rows.close();
      }
      if (count > 0) {
        await this.safeExecuteSql(
          'INSERT OR IGNORE INTO theme_sites(theme_id, site_id) VALUES (?, ?)',
          [themeId, siteId]);
      }
    }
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
