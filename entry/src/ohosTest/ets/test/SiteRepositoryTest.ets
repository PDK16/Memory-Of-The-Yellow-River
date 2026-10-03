import { describe, it, expect } from '@ohos/hypium';
import { SiteRepository, SiteFilters } from '../../../main/ets/repository/SiteRepository';
import { Site } from '../../../main/ets/model/Site';
import { getTestStore } from './TestEnv';

const EXPECTED_CITIES: string[] = ['三门峡', '洛阳', '郑州', '开封', '濮阳'];

function getRepo(): Promise<SiteRepository> {
  return getTestStore().then((store) => new SiteRepository(store));
}

export default function siteRepositoryTest() {
  describe('SiteRepositoryTest', () => {
    it('querySites_emptyFilter_returnsAllSeed', 0, async () => {
      const repo: SiteRepository = await getRepo();
      const filters: SiteFilters = {};
      const sites: Site[] = await repo.querySites(filters);
      expect(sites.length >= 30).assertTrue();
    });

    it('querySites_eraCity_filtersBoth', 0, async () => {
      const repo: SiteRepository = await getRepo();
      const filters: SiteFilters = { era: '仰韶', city: '三门峡' };
      const sites: Site[] = await repo.querySites(filters);
      expect(sites.length >= 1).assertTrue();
      for (let i = 0; i < sites.length; i++) {
        expect(sites[i].era).assertEqual('仰韶');
        expect(sites[i].city).assertEqual('三门峡');
      }
    });

    it('querySites_keyword_hitsSearchText', 0, async () => {
      const repo: SiteRepository = await getRepo();
      const filters: SiteFilters = {};
      const sites: Site[] = await repo.querySites(filters, '彩陶');
      expect(sites.length >= 1).assertTrue();
      for (let i = 0; i < sites.length; i++) {
        const s: Site = sites[i];
        const searchText: string = s.name + s.intro + s.archaeology;
        expect(searchText.includes('彩陶')).assertTrue();
      }
    });

    it('getSiteById_unknownId_returnsUndefined', 0, async () => {
      const repo: SiteRepository = await getRepo();
      const site: Site | undefined = await repo.getSiteById(99999);
      expect(site === undefined).assertTrue();
    });

    it('getDistinct_city_includesExpected', 0, async () => {
      const repo: SiteRepository = await getRepo();
      const cities: string[] = await repo.getDistinct('city');
      expect(cities.length >= EXPECTED_CITIES.length).assertTrue();
      for (let i = 0; i < EXPECTED_CITIES.length; i++) {
        expect(cities.includes(EXPECTED_CITIES[i])).assertTrue();
      }
    });
  });
}
