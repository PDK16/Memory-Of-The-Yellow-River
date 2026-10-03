import abilityTest from './Ability.test';
import geoJsonParserTest from './GeoJsonParserTest';
import siteRepositoryTest from './SiteRepositoryTest';
import userDataRepositoryTest from './UserDataRepositoryTest';
import searchServiceTest from './SearchServiceTest';
import recommendServiceTest from './RecommendServiceTest';

export default function testsuite() {
  abilityTest();
  geoJsonParserTest();
  siteRepositoryTest();
  userDataRepositoryTest();
  searchServiceTest();
  recommendServiceTest();
}
