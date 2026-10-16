import { relationalStore } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Theme, ThemeGraph, ThemeNode, ThemeEdge } from '../model/Theme';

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
    const bucket: relationalStore.ValuesBucket = {
      'name': trimmed,
      'desc': desc,
      'created_at': now
    };
    const rowId: number = await this.store.insert('themes', bucket);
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
      const predicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates('themes');
      predicates.equalTo('id', themeId);
      const bucket: relationalStore.ValuesBucket = {
        'name': trimmed
      };
      await this.store.update(bucket, predicates);
    } catch (error) {
      hilog.error(0x0000, TAG, 'renameTheme failed: %{public}s', JSON.stringify(error));
      throw new Error('renameTheme failed');
    }
  }

  async deleteTheme(themeId: number): Promise<void> {
    try {
      const edgePredicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates('theme_sites');
      edgePredicates.equalTo('theme_id', themeId);
      await this.store.delete(edgePredicates);
      const themePredicates: relationalStore.RdbPredicates =
        new relationalStore.RdbPredicates('themes');
      themePredicates.equalTo('id', themeId);
      await this.store.delete(themePredicates);
    } catch (error) {
      hilog.error(0x0000, TAG, 'deleteTheme failed: %{public}s', JSON.stringify(error));
      throw new Error('deleteTheme failed');
    }
  }

  async bindSiteToTheme(themeId: number, siteId: number): Promise<void> {
    const sql: string = 'INSERT OR IGNORE INTO theme_sites(theme_id, site_id) VALUES (?, ?)';
    try {
      await this.store.executeSql(sql, [themeId, siteId]);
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
    } catch (error) {
      hilog.error(0x0000, TAG, 'unbindSiteFromTheme failed: %{public}s', JSON.stringify(error));
      throw new Error('unbindSiteFromTheme failed');
    }
  }

  async getThemeGraph(): Promise<ThemeGraph> {
    const themeSql: string = 'SELECT t.id, t.name, COUNT(ts.site_id) AS cnt FROM themes t ' +
      'LEFT JOIN theme_sites ts ON ts.theme_id = t.id GROUP BY t.id, t.name ORDER BY t.id';
    const edgeSql: string = 'SELECT theme_id, site_id FROM theme_sites ORDER BY theme_id, site_id';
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
}
