import { describe, it, expect } from '@ohos/hypium';
import { SyncService, SyncStatus } from '../../../main/ets/services/SyncService';
import { getTestStore } from './TestEnv';

export default function syncServiceTest() {
  describe('SyncServiceTest', () => {
    it('init_thenGetStatus_isValid', 0, async () => {
      const svc: SyncService = new SyncService(await getTestStore());
      await svc.init();
      const status: SyncStatus = svc.getSyncStatus();
      expect(Array.isArray(status.deviceList)).assertTrue();
      expect(status.pendingCount).assertEqual(0);
      expect(status.conflictCount).assertEqual(0);
      expect(status.lastSyncTime >= 0).assertTrue();
    });

    it('notifyLocalChange_incrementsPending', 0, async () => {
      const svc: SyncService = new SyncService(await getTestStore());
      svc.notifyLocalChange();
      svc.notifyLocalChange();
      const status: SyncStatus = svc.getSyncStatus();
      expect(status.pendingCount).assertEqual(2);
    });

    it('push_offline_doesNotThrow', 0, async () => {
      const svc: SyncService = new SyncService(await getTestStore());
      await svc.init();
      await svc.push();
      await svc.pull();
      await svc.pushPull();
      expect(true).assertTrue();
    });

    it('simulateRemoteNoteChange_firesCallback', 0, async () => {
      const svc: SyncService = new SyncService(await getTestStore());
      let fired = false;
      svc.onNoteChanged((): void => {
        fired = true;
      });
      svc.simulateRemoteNoteChange(3);
      expect(fired).assertTrue();
      expect(svc.getSyncStatus().conflictCount).assertEqual(1);
    });

    it('dataChange_remoteNoteUpdate_firesCallback', 0, async () => {
      const svc: SyncService = new SyncService(await getTestStore());
      let calls = 0;
      svc.onNoteChanged((): void => {
        calls++;
      });
      svc.simulateRemoteDataChange('notes', 5);
      expect(calls).assertEqual(1);
      expect(svc.getSyncStatus().conflictCount).assertEqual(1);
      svc.simulateRemoteDataChange('favorites', 7);
      expect(calls).assertEqual(1);
      expect(svc.getSyncStatus().conflictCount).assertEqual(1);
    });
  });
}
