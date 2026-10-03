import abilityTest from './Ability.test';
import geoJsonParserTest from './GeoJsonParserTest';
import siteRepositoryTest from './SiteRepositoryTest';

export default function testsuite() {
  abilityTest();
  geoJsonParserTest();
  siteRepositoryTest();
}
