import { describe, it, expect } from '@ohos/hypium';
import { SearchService, FilterOptions } from '../../../main/ets/services/SearchService';
import { SiteFilters } from '../../../main/ets/repository/SiteRepository';
import { Site } from '../../../main/ets/model/Site';
import { getTestStore } from './TestEnv';

const EXPECTED_ERAS: string[] = ['仰韶', '龙山', '夏商', '周', '汉唐', '宋'];
const EXPECTED_CITIES: string[] = ['三门峡', '洛阳', '郑州', '开封', '濮阳'];

export default function searchServiceTest() {
  describe('SearchServiceTest', () => {
    it('search_emptyKeyword_returnsAll', 0, async () => {
      const svc: SearchService = new SearchService(await getTestStore());
      const filters: SiteFilters = {};
      const sites: Site[] = await svc.search('', filters);
      expect(sites.length >= 30).assertTrue();
    });

    it('search_whitespace_treatedAsAll', 0, async () => {
      const svc: SearchService = new SearchService(await getTestStore());
      const filters: SiteFilters = {};
      const sites: Site[] = await svc.search('   ', filters);
      expect(sites.length >= 30).assertTrue();
    });

    it('filterSites_eraAndCity_filtersBoth', 0, async () => {
      const svc: SearchService = new SearchService(await getTestStore());
      const filters: SiteFilters = { era: '仰韶', city: '三门峡' };
      const sites: Site[] = await svc.filterSites(filters);
      expect(sites.length >= 1).assertTrue();
      for (let i = 0; i < sites.length; i++) {
        expect(sites[i].era).assertEqual('仰韶');
        expect(sites[i].city).assertEqual('三门峡');
      }
    });

    it('getFilterOptions_distinctValues', 0, async () => {
      const svc: SearchService = new SearchService(await getTestStore());
      const options: FilterOptions = await svc.getFilterOptions();
      for (let i = 0; i < EXPECTED_ERAS.length; i++) {
        expect(options.eras.includes(EXPECTED_ERAS[i])).assertTrue();
      }
      for (let i = 0; i < EXPECTED_CITIES.length; i++) {
        expect(options.cities.includes(EXPECTED_CITIES[i])).assertTrue();
      }
      expect(options.types.length >= 3).assertTrue();
    });
  });
}
