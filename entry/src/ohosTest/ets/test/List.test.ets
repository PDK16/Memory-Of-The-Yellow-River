import abilityTest from './Ability.test';
import geoJsonParserTest from './GeoJsonParserTest';
import siteRepositoryTest from './SiteRepositoryTest';
import userDataRepositoryTest from './UserDataRepositoryTest';
import searchServiceTest from './SearchServiceTest';
import recommendServiceTest from './RecommendServiceTest';
import syncServiceTest from './SyncServiceTest';
import devSyncMockTest from './DevSyncMockTest';
import backupServiceTest from './BackupServiceTest';
import twinServiceTest from './TwinServiceTest';
import themeRepositoryTest from './ThemeRepositoryTest';

export default function testsuite() {
  abilityTest();
  geoJsonParserTest();
  siteRepositoryTest();
  userDataRepositoryTest();
  searchServiceTest();
  recommendServiceTest();
  syncServiceTest();
  devSyncMockTest();
  backupServiceTest();
  twinServiceTest();
  themeRepositoryTest();
}
