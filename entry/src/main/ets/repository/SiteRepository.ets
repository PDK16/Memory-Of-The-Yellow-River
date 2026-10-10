import { relationalStore } from '@kit.ArkData';
import { Site, siteFromRow } from '../model/Site';

export interface SiteFilters {
  era?: string;
  type?: string;
  city?: string;
}

export class SiteRepository {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async querySites(filters: SiteFilters, keyword?: string,
    limit: number = 100): Promise<Site[]> {
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('sites');
    if (filters.era !== undefined && filters.era !== '') {
      predicates.equalTo('era', filters.era);
    }
    if (filters.type !== undefined && filters.type !== '') {
      predicates.equalTo('type', filters.type);
    }
    if (filters.city !== undefined && filters.city !== '') {
      predicates.equalTo('city', filters.city);
    }
    if (keyword !== undefined) {
      const kw: string = keyword.trim();
      if (kw !== '') {
        predicates.like('search_text', `%${kw}%`);
      }
    }
    const safeLimit: number = Math.max(1, limit);
    predicates.limitAs(safeLimit);
    predicates.orderByAsc('id');
    const resultSet: relationalStore.ResultSet = await this.store.query(predicates);
    const sites: Site[] = [];
    try {
      while (resultSet.goToNextRow()) {
        sites.push(siteFromRow(resultSet));
      }
    } finally {
      resultSet.close();
    }
    return sites;
  }

  async getSiteById(id: number): Promise<Site | undefined> {
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('sites');
    predicates.equalTo('id', id);
    const resultSet: relationalStore.ResultSet = await this.store.query(predicates);
    try {
      if (resultSet.goToNextRow()) {
        return siteFromRow(resultSet);
      }
      return undefined;
    } finally {
      resultSet.close();
    }
  }

  async updateImages(id: number, images: string[]): Promise<void> {
    const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('sites');
    predicates.equalTo('id', id);
    const bucket: relationalStore.ValuesBucket = {
      'images': images.join(',')
    };
    await this.store.update(bucket, predicates);
  }

  async getDistinct(field: string): Promise<string[]> {
    let column: string = '';
    if (field === 'era' || field === 'type' || field === 'city') {
      column = field;
    } else {
      return [];
    }
    const resultSet: relationalStore.ResultSet =
      await this.store.querySql(`SELECT DISTINCT ${column} AS v FROM sites ORDER BY v`);
    const values: string[] = [];
    try {
      while (resultSet.goToNextRow()) {
        values.push(resultSet.getString(resultSet.getColumnIndex('v')));
      }
    } finally {
      resultSet.close();
    }
    return values;
  }
}
