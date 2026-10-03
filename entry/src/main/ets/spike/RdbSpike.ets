import { relationalStore } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';

const TAG: string = 'RdbSpike';

export class RdbSpike {
  static async run(context: Context): Promise<void> {
    let store: relationalStore.RdbStore | undefined = undefined;
    try {
      const config: relationalStore.StoreConfig = {
        name: 'huanghe_spike.db',
        securityLevel: relationalStore.SecurityLevel.S1
      };
      store = await relationalStore.getRdbStore(context, config);
      hilog.info(0x0000, TAG, 'spike: rdb store opened');
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(0x0000, TAG, 'spike: getRdbStore failed, code=%{public}d msg=%{public}s', err.code, err.message);
      return;
    }
    if (store === undefined) {
      return;
    }
    try {
      await store.executeSql('CREATE TABLE IF NOT EXISTS notes ' +
        '(id INTEGER PRIMARY KEY AUTOINCREMENT, content TEXT, updated_at INTEGER)');
      hilog.info(0x0000, TAG, 'spike: notes table created');
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(0x0000, TAG, 'spike: create table failed, code=%{public}d msg=%{public}s', err.code, err.message);
      return;
    }
    try {
      const value: relationalStore.ValuesBucket = {
        'content': 'spike note',
        'updated_at': Date.now()
      };
      const rowId = await store.insert('notes', value);
      hilog.info(0x0000, TAG, 'spike: insert row id=%{public}d', rowId);
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(0x0000, TAG, 'spike: insert failed, code=%{public}d msg=%{public}s', err.code, err.message);
    }
    try {
      await store.setDistributedTables(['notes']);
      hilog.info(0x0000, TAG, 'spike: setDistributedTables OK');
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(0x0000, TAG, 'spike: setDistributedTables failed, code=%{public}d msg=%{public}s', err.code, err.message);
    }
    try {
      const predicates = new relationalStore.RdbPredicates('notes');
      store.sync(relationalStore.SyncMode.SYNC_MODE_PUSH, predicates, (err, result) => {
        if (err) {
          hilog.error(0x0000, TAG, 'spike: sync PUSH failed, code=%{public}d msg=%{public}s', err.code, err.message);
        } else {
          hilog.info(0x0000, TAG, 'spike: sync PUSH completed, result=%{public}s', JSON.stringify(result));
        }
      });
      store.sync(relationalStore.SyncMode.SYNC_MODE_PULL, predicates, (err, result) => {
        if (err) {
          hilog.error(0x0000, TAG, 'spike: sync PULL failed, code=%{public}d msg=%{public}s', err.code, err.message);
        } else {
          hilog.info(0x0000, TAG, 'spike: sync PULL completed, result=%{public}s', JSON.stringify(result));
        }
      });
      hilog.info(0x0000, TAG, 'spike: sync PUSH+PULL called');
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(0x0000, TAG, 'spike: sync threw, code=%{public}d msg=%{public}s', err.code, err.message);
    }
    try {
      store.on('dataChange', relationalStore.SubscribeType.SUBSCRIBE_TYPE_REMOTE, (devices) => {
        hilog.info(0x0000, TAG, 'spike: dataChange devices=%{public}s', JSON.stringify(devices));
      });
      hilog.info(0x0000, TAG, 'spike: dataChange subscribed');
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(0x0000, TAG, 'spike: on dataChange failed, code=%{public}d msg=%{public}s', err.code, err.message);
    }
  }
}
