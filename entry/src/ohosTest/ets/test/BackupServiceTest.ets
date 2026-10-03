import { describe, it, expect } from '@ohos/hypium';
import { fileIo } from '@kit.CoreFileKit';
import { BackupService } from '../../../main/ets/services/BackupService';
import { UserDataRepository } from '../../../main/ets/repository/UserDataRepository';
import { getTestStore, getTestContext } from './TestEnv';

export default function backupServiceTest() {
  describe('BackupServiceTest', () => {
    it('export_thenImport_restoresAll', 0, async () => {
      const store = await getTestStore();
      const ctx = await getTestContext();
      const userRepo: UserDataRepository = new UserDataRepository(store);
      await userRepo.addFavorite(1);
      await userRepo.addNote(1, '备份测试笔记');
      const backup: BackupService = new BackupService(store, ctx);
      const path: string = await backup.exportAll();

      await store.executeSql('DELETE FROM site_tags');
      await store.executeSql('DELETE FROM notes');
      await store.executeSql('DELETE FROM favorites');
      const afterDelete = await userRepo.listFavorites();
      expect(afterDelete.length).assertEqual(0);

      await backup.importAll(path);
      const restored = await userRepo.listFavorites();
      let hasSite1 = false;
      for (let i = 0; i < restored.length; i++) {
        if (restored[i].site.id === 1) {
          hasSite1 = true;
        }
      }
      expect(hasSite1).assertTrue();
      const notes = await userRepo.listNotesBySite(1);
      let hasNote = false;
      for (let i = 0; i < notes.length; i++) {
        if (notes[i].content === '备份测试笔记') {
          hasNote = true;
        }
      }
      expect(hasNote).assertTrue();
    });

    it('exportAll_fileExists_nonEmpty', 0, async () => {
      const store = await getTestStore();
      const ctx = await getTestContext();
      const backup: BackupService = new BackupService(store, ctx);
      const path: string = await backup.exportAll();
      expect(fileIo.accessSync(path)).assertTrue();
      const text: string = await fileIo.readText(path);
      expect(text.length > 0).assertTrue();
    });

    it('importAll_invalidPath_throws', 0, async () => {
      const store = await getTestStore();
      const ctx = await getTestContext();
      const backup: BackupService = new BackupService(store, ctx);
      let threw = false;
      try {
        await backup.importAll('/data/local/tmp/no_such_backup.json');
      } catch (error) {
        threw = true;
      }
      expect(threw).assertTrue();
    });
  });
}
