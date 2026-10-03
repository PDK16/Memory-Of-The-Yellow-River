import { relationalStore } from '@kit.ArkData';
import { connection } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'SyncService';

export interface SyncStatus {
  deviceList: string[];
  lastSyncTime: number;
  pendingCount: number;
  conflictCount: number;
}

const DISTRIBUTED_TABLES: string[] =
  ['favorites', 'notes', 'tags', 'site_tags', 'themes', 'theme_sites'];

export class SyncService {
  private store: relationalStore.RdbStore;
  private deviceList: string[] = [];
  private lastSyncTime: number = 0;
  private pendingCount: number = 0;
  private conflictCount: number = 0;
  private noteChangedCb: (() => void) | undefined = undefined;
  private dataChangeObserver: (changes: Array<relationalStore.ChangeInfo>) => void =
    (changes: Array<relationalStore.ChangeInfo>): void => {
      this.onRemoteDataChange(changes);
    };
  private netConn: connection.NetConnection | undefined = undefined;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async init(): Promise<void> {
    try {
      await this.store.setDistributedTables(DISTRIBUTED_TABLES);
      hilog.info(0x0000, TAG, 'setDistributedTables ok');
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'setDistributedTables failed: %{public}s', JSON.stringify(err));
    }
    try {
      this.store.on('dataChange', relationalStore.SubscribeType.SUBSCRIBE_TYPE_REMOTE,
        this.dataChangeObserver);
      hilog.info(0x0000, TAG, 'dataChange subscribed');
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'subscribe dataChange failed: %{public}s', JSON.stringify(err));
    }
    try {
      const netConn: connection.NetConnection = connection.createNetConnection();
      netConn.on('netAvailable', (data: connection.NetHandle): void => {
        hilog.info(0x0000, TAG, 'netAvailable -> auto pushPull');
        this.pushPull();
      });
      netConn.register((error: BusinessError) => {
        if (error) {
          hilog.warn(0x0000, TAG, 'net register failed: %{public}s', JSON.stringify(error));
          return;
        }
        hilog.info(0x0000, TAG, 'net monitor registered');
      });
      this.netConn = netConn;
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'netAvailable setup failed: %{public}s', JSON.stringify(err));
    }
  }

  private onRemoteDataChange(changes: Array<relationalStore.ChangeInfo>): void {
    hilog.info(0x0000, TAG, 'remote dataChange: %{public}s', JSON.stringify(changes));
    let notesChanged = false;
    for (let i = 0; i < changes.length; i++) {
      if (changes[i].table === 'notes') {
        notesChanged = true;
      }
    }
    if (!notesChanged) {
      return;
    }
    this.conflictCount++;
    if (this.noteChangedCb !== undefined) {
      this.noteChangedCb();
    }
  }

  async push(): Promise<void> {
    await this.doSync(relationalStore.SyncMode.SYNC_MODE_PUSH);
  }

  async pull(): Promise<void> {
    await this.doSync(relationalStore.SyncMode.SYNC_MODE_PULL);
  }

  async pushPull(): Promise<void> {
    await this.push();
    await this.pull();
    this.lastSyncTime = Date.now();
    this.pendingCount = 0;
    hilog.info(0x0000, TAG, 'pushPull done');
  }

  private async doSync(mode: relationalStore.SyncMode): Promise<void> {
    try {
      const predicates: relationalStore.RdbPredicates = new relationalStore.RdbPredicates('notes');
      const result: Array<[string, number]> = await this.store.sync(mode, predicates);
      hilog.info(0x0000, TAG, 'sync mode=%{public}d result=%{public}s', mode, JSON.stringify(result));
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'sync mode=%{public}d failed: %{public}s', mode, JSON.stringify(err));
    }
  }

  notifyLocalChange(): void {
    this.pendingCount++;
    hilog.info(0x0000, TAG, 'notifyLocalChange pending=%{public}d', this.pendingCount);
  }

  getSyncStatus(): SyncStatus {
    const status: SyncStatus = {
      deviceList: this.deviceList.slice(0),
      lastSyncTime: this.lastSyncTime,
      pendingCount: this.pendingCount,
      conflictCount: this.conflictCount
    };
    return status;
  }

  onNoteChanged(cb: () => void): void {
    this.noteChangedCb = cb;
  }

  simulateRemoteNoteChange(noteId: number): void {
    hilog.info(0x0000, TAG, 'simulateRemoteNoteChange noteId=%{public}d', noteId);
    this.simulateRemoteDataChange('notes', noteId);
  }

  simulateRemoteDataChange(table: string, rowId: number): void {
    const info: relationalStore.ChangeInfo = {
      table: table,
      type: relationalStore.ChangeType.DATA_CHANGE,
      inserted: [],
      updated: [rowId],
      deleted: []
    };
    const changes: Array<relationalStore.ChangeInfo> = [info];
    this.onRemoteDataChange(changes);
  }

  dispose(): void {
    try {
      this.store.off('dataChange', relationalStore.SubscribeType.SUBSCRIBE_TYPE_REMOTE,
        this.dataChangeObserver);
    } catch (error) {
      hilog.warn(0x0000, TAG, 'off dataChange failed: %{public}s', JSON.stringify(error));
    }
    if (this.netConn !== undefined) {
      this.netConn.unregister((error: BusinessError) => {
        if (error) {
          hilog.warn(0x0000, TAG, 'net unregister failed: %{public}s', JSON.stringify(error));
        }
      });
      this.netConn = undefined;
    }
    this.noteChangedCb = undefined;
  }
}
