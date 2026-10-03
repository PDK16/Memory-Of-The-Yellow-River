import { describe, it, expect } from '@ohos/hypium';
import { DevSyncMock } from '../../../main/ets/common/DevSyncMock';

export default function devSyncMockTest() {
  describe('DevSyncMockTest', () => {
    it('disabled_simulateChange_ignored', 0, () => {
      DevSyncMock.clear();
      DevSyncMock.simulateChange();
      expect(DevSyncMock.pendingCount()).assertEqual(0);
      expect(DevSyncMock.isEnabled()).assertFalse();
    });

    it('enabled_simulateChange_incrementsPending', 0, () => {
      DevSyncMock.clear();
      DevSyncMock.enable();
      DevSyncMock.simulateChange();
      DevSyncMock.simulateChange();
      expect(DevSyncMock.isEnabled()).assertTrue();
      expect(DevSyncMock.pendingCount()).assertEqual(2);
    });

    it('simulateSyncDone_resetsPending', 0, () => {
      DevSyncMock.clear();
      DevSyncMock.enable();
      DevSyncMock.simulateChange();
      DevSyncMock.simulateSyncDone();
      expect(DevSyncMock.pendingCount()).assertEqual(0);
    });

    it('onDataChange_firesListener', 0, () => {
      DevSyncMock.clear();
      let fired = false;
      DevSyncMock.onDataChange((): void => {
        fired = true;
      });
      DevSyncMock.enable();
      DevSyncMock.simulateChange();
      expect(fired).assertTrue();
    });
  });
}
