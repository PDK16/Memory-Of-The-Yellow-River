import abilityTest from './Ability.test';
import geoJsonParserTest from './GeoJsonParserTest';
import siteRepositoryTest from './SiteRepositoryTest';
import userDataRepositoryTest from './UserDataRepositoryTest';
import searchServiceTest from './SearchServiceTest';
import recommendServiceTest from './RecommendServiceTest';
import syncServiceTest from './SyncServiceTest';
import devSyncMockTest from './DevSyncMockTest';

export default function testsuite() {
  abilityTest();
  geoJsonParserTest();
  siteRepositoryTest();
  userDataRepositoryTest();
  searchServiceTest();
  recommendServiceTest();
  syncServiceTest();
  devSyncMockTest();
}
