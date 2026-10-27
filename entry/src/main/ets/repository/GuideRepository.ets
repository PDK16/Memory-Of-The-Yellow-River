import { relationalStore } from '@kit.ArkData';
import { Guide, guideFromRow } from '../model/Guide';

export class GuideRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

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
