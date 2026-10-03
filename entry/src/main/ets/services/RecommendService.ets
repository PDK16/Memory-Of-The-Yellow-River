import { relationalStore } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'RecommendService';

export class RecommendService {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async recordAction(siteId: number, action: string): Promise<void> {
    const bucket: relationalStore.ValuesBucket = {
      'site_id': siteId,
      'action': action,
      'ts': Date.now()
    };
    try {
      await this.store.insert('behavior_logs', bucket);
    } catch (error) {
      hilog.error(0x0000, TAG, 'recordAction failed: %{public}s', JSON.stringify(error));
    }
  }
}
