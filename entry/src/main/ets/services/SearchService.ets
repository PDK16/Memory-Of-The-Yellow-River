import { relationalStore } from '@kit.ArkData';
import { SiteRepository, SiteFilters } from '../repository/SiteRepository';
import { Site } from '../model/Site';

export interface FilterOptions {
  eras: string[];
  types: string[];
  cities: string[];
}

export class SearchService {
  private repo: SiteRepository;

  constructor(store: relationalStore.RdbStore) {
    this.repo = new SiteRepository(store);
  }

  async search(keyword: string, filters: SiteFilters): Promise<Site[]> {
    const kw: string = keyword.trim();
    return this.repo.querySites(filters, kw === '' ? undefined : kw, 100);
  }

  async filterSites(filters: SiteFilters): Promise<Site[]> {
    return this.repo.querySites(filters, undefined, 100);
  }

  async getFilterOptions(): Promise<FilterOptions> {
    const eras: string[] = await this.repo.getDistinct('era');
    const types: string[] = await this.repo.getDistinct('type');
    const cities: string[] = await this.repo.getDistinct('city');
    return { eras: eras, types: types, cities: cities };
  }
}
