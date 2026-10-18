import { relationalStore } from '@kit.ArkData';
import { Guide, guideFromRow } from '../model/Guide';

/** 攻略（UGC）本地 RDB 存取 */
export class GuideRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  /** 按更新时间倒序列出全部攻略 */
  async listGuides(): Promise<Guide[]> {
    const resultSet: relationalStore.ResultSet =
      await this.store.querySql('SELECT * FROM guides ORDER BY updated_at DESC');
    const list: Guide[] = [];
    try {
      while (resultSet.goToNextRow()) {
        list.push(guideFromRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return list;
  }

  /** 按作者列出攻略（"我的攻略"模块） */
  async listGuidesByAuthor(author: string): Promise<Guide[]> {
    const resultSet: relationalStore.ResultSet =
      await this.store.querySql('SELECT * FROM guides WHERE author = ? ORDER BY updated_at DESC', [author]);
    const list: Guide[] = [];
    try {
      while (resultSet.goToNextRow()) {
        list.push(guideFromRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return list;
  }

  /** 按 id 查攻略，不存在返回 undefined */
  async getGuideById(id: number): Promise<Guide | undefined> {
    const resultSet: relationalStore.ResultSet =
      await this.store.querySql('SELECT * FROM guides WHERE id = ?', [id]);
    try {
      if (resultSet.goToNextRow()) {
        return guideFromRow(resultSet);
      }
    } finally {
      resultSet.close();
    }
    return undefined;
  }

  /** 新增攻略，返回自增 id */
  async addGuide(title: string, content: string, cover: string,
    mediaJson: string, author: string, now: number): Promise<number> {
    const bucket: relationalStore.ValuesBucket = {
      'title': title,
      'content': content,
      'cover': cover,
      'media_json': mediaJson,
      'author': author,
      'created_at': now,
      'updated_at': now
    };
    return await this.store.insert('guides', bucket);
  }

  /** 更新攻略（保留原作者与创建时间，刷新更新时间） */
  async updateGuide(id: number, title: string, content: string, cover: string,
    mediaJson: string, now: number): Promise<void> {
    await this.store.executeSql(
      'UPDATE guides SET title = ?, content = ?, cover = ?, media_json = ?, updated_at = ? WHERE id = ?',
      [title, content, cover, mediaJson, now, id]);
  }

  async deleteGuide(id: number): Promise<void> {
    await this.store.executeSql('DELETE FROM guides WHERE id = ?', [id]);
  }
}
