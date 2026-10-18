import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SyncService } from '../services/SyncService';

const TAG = 'DbHelper';
const DB_NAME = 'huanghe.db';
const TEST_DB_NAME = 'huanghe_test.db';

export class SiteSeedRaw {
  name: string = '';
  era: string = '';
  type: string = '';
  city: string = '';
  lng: number = 0;
  lat: number = 0;
  intro: string = '';
  archaeology: string = '';
  events: string = '';
  poems: string = '';
  tourism: string = '';
  images: string[] = [];
}

const DDL: string[] = [
  `CREATE TABLE IF NOT EXISTS sites (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    era TEXT NOT NULL,
    type TEXT NOT NULL,
    city TEXT NOT NULL,
    lng REAL NOT NULL DEFAULT 0,
    lat REAL NOT NULL DEFAULT 0,
    intro TEXT,
    archaeology TEXT,
    events TEXT,
    poems TEXT,
    tourism TEXT,
    images TEXT,
    search_text TEXT
  )`,
  `CREATE TABLE IF NOT EXISTS favorites (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    site_id INTEGER NOT NULL,
    user_id TEXT NOT NULL DEFAULT 'local',
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    deleted INTEGER NOT NULL DEFAULT 0,
    UNIQUE(site_id, user_id)
  )`,
  `CREATE TABLE IF NOT EXISTS notes (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    site_id INTEGER NOT NULL,
    content TEXT NOT NULL,
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )`,
  `CREATE TABLE IF NOT EXISTS tags (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE,
    is_preset INTEGER DEFAULT 0,
    updated_at INTEGER NOT NULL DEFAULT 0,
    deleted INTEGER NOT NULL DEFAULT 0
  )`,
  `CREATE TABLE IF NOT EXISTS site_tags (
    favorite_id INTEGER NOT NULL,
    tag_id INTEGER NOT NULL,
    PRIMARY KEY(favorite_id, tag_id)
  )`,
  `CREATE TABLE IF NOT EXISTS themes (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    "desc" TEXT,
    created_at INTEGER NOT NULL,
    client_id TEXT,
    updated_at INTEGER NOT NULL DEFAULT 0,
    deleted INTEGER NOT NULL DEFAULT 0
  )`,
  `CREATE TABLE IF NOT EXISTS theme_sites (
    theme_id INTEGER NOT NULL,
    site_id INTEGER NOT NULL,
    PRIMARY KEY(theme_id, site_id)
  )`,
  `CREATE TABLE IF NOT EXISTS behavior_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    site_id INTEGER NOT NULL,
    action TEXT NOT NULL,
    ts INTEGER NOT NULL
  )`,
  `CREATE TABLE IF NOT EXISTS guides (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    content TEXT NOT NULL,
    cover TEXT,
    media_json TEXT NOT NULL DEFAULT '[]',
    author TEXT NOT NULL DEFAULT '游客',
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL
  )`,
  `CREATE TABLE IF NOT EXISTS app_meta (
    key TEXT PRIMARY KEY,
    value TEXT
  )`
];

export class DbHelper {
  private static storePromise: Promise<relationalStore.RdbStore> | undefined = undefined;
  private static testStorePromise: Promise<relationalStore.RdbStore> | undefined = undefined;

  public static getRdbStore(context: common.Context): Promise<relationalStore.RdbStore> {
    const existing: Promise<relationalStore.RdbStore> | undefined = DbHelper.storePromise;
    if (existing !== undefined) {
      return existing;
    }
    const created: Promise<relationalStore.RdbStore> = DbHelper.createStore(context, DB_NAME);
    DbHelper.storePromise = created;
    created.catch((): void => {
      if (DbHelper.storePromise === created) {
        DbHelper.storePromise = undefined;
      }
    });
    return created;
  }

  public static getTestStore(context: common.Context): Promise<relationalStore.RdbStore> {
    const existing: Promise<relationalStore.RdbStore> | undefined = DbHelper.testStorePromise;
    if (existing !== undefined) {
      return existing;
    }
    const created: Promise<relationalStore.RdbStore> =
      DbHelper.deleteTestStore(context).then((): Promise<relationalStore.RdbStore> =>
        DbHelper.createStore(context, TEST_DB_NAME));
    DbHelper.testStorePromise = created;
    created.catch((): void => {
      if (DbHelper.testStorePromise === created) {
        DbHelper.testStorePromise = undefined;
      }
    });
    return created;
  }

  private static async deleteTestStore(context: common.Context): Promise<void> {
    try {
      const config: relationalStore.StoreConfig = {
        name: TEST_DB_NAME,
        securityLevel: relationalStore.SecurityLevel.S1
      };
      await relationalStore.deleteRdbStore(context, config);
    } catch (error) {
      hilog.warn(0x0000, TAG, 'deleteStore skipped: %{public}s', JSON.stringify(error));
    }
  }

  private static async createStore(context: common.Context,
    dbName: string): Promise<relationalStore.RdbStore> {
    const config: relationalStore.StoreConfig = {
      name: dbName,
      securityLevel: relationalStore.SecurityLevel.S1
    };
    const store: relationalStore.RdbStore = await relationalStore.getRdbStore(context, config);
    await DbHelper.createTables(store);
    await DbHelper.migrateSchema(store);
    await DbHelper.insertPresetTags(store);
    await DbHelper.seedSites(context, store);
    return store;
  }

  /** 老库 additive 升级：补齐软删除/时间戳/client_id 列，并回填存量主题的 client_id。 */
  private static async migrateSchema(store: relationalStore.RdbStore): Promise<void> {
    const columns: string[][] = [
      ['favorites', 'deleted', 'INTEGER NOT NULL DEFAULT 0'],
      ['tags', 'updated_at', 'INTEGER NOT NULL DEFAULT 0'],
      ['tags', 'deleted', 'INTEGER NOT NULL DEFAULT 0'],
      ['themes', 'client_id', 'TEXT'],
      ['themes', 'updated_at', 'INTEGER NOT NULL DEFAULT 0'],
      ['themes', 'deleted', 'INTEGER NOT NULL DEFAULT 0']
    ];
    for (let i = 0; i < columns.length; i++) {
      await DbHelper.addColumnIfMissing(store, columns[i][0], columns[i][1], columns[i][2]);
    }
    try {
      await store.executeSql(
        "UPDATE themes SET client_id = 'legacy_' || id WHERE client_id IS NULL OR client_id = ''");
      await store.executeSql('UPDATE themes SET updated_at = created_at WHERE updated_at = 0');
    } catch (error) {
      hilog.warn(0x0000, TAG, 'migrate themes backfill failed: %{public}s', JSON.stringify(error));
    }
  }

  private static async addColumnIfMissing(store: relationalStore.RdbStore,
    table: string, column: string, ddl: string): Promise<void> {
    try {
      const rows: relationalStore.ResultSet = await store.querySql(`PRAGMA table_info(${table})`);
      let exists: boolean = false;
      try {
        while (rows.goToNextRow()) {
          if (rows.getString(rows.getColumnIndex('name')) === column) {
            exists = true;
          }
        }
      } finally {
        rows.close();
      }
      if (!exists) {
        await store.executeSql(`ALTER TABLE ${table} ADD COLUMN ${column} ${ddl}`);
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'addColumnIfMissing %{public}s.%{public}s failed: %{public}s',
        table, column, JSON.stringify(error));
    }
  }

  private static async createTables(store: relationalStore.RdbStore): Promise<void> {
    for (let i = 0; i < DDL.length; i++) {
      try {
        await store.executeSql(DDL[i]);
      } catch (error) {
        hilog.error(0x0000, TAG, 'createTables[%{public}d] failed: %{public}s', i, JSON.stringify(error));
        throw new Error(`createTables failed at index ${i}`);
      }
    }
  }

  private static async insertPresetTags(store: relationalStore.RdbStore): Promise<void> {
    try {
      const countRows: relationalStore.ResultSet =
        await store.querySql('SELECT COUNT(*) AS c FROM tags');
      let count: number = 0;
      try {
        if (countRows.goToNextRow()) {
          count = countRows.getLong(countRows.getColumnIndex('c'));
        }
      } finally {
        countRows.close();
      }
      if (count > 0) {
        return;
      }
      const sql: string = `INSERT OR IGNORE INTO tags(name, is_preset) VALUES (?, 1)`;
      const preset: string[] = ['待实地探访', '已去过', '研究资料'];
      for (let i = 0; i < preset.length; i++) {
        await store.executeSql(sql, [preset[i]]);
      }
    } catch (error) {
      hilog.error(0x0000, TAG, 'insertPresetTags failed: %{public}s', JSON.stringify(error));
    }
  }

  private static readonly SEED_VERSION: string = '2';

  private static async readMetaValue(store: relationalStore.RdbStore, key: string): Promise<string> {
    let value: string = '';
    const rows: relationalStore.ResultSet =
      await store.querySql('SELECT value FROM app_meta WHERE key = ?', [key]);
    try {
      if (rows.goToNextRow()) {
        value = rows.getString(rows.getColumnIndex('value'));
      }
    } finally {
      rows.close();
    }
    return value;
  }

  private static async seedSites(context: common.Context,
    store: relationalStore.RdbStore): Promise<void> {
    try {
      const savedVersion: string = await DbHelper.readMetaValue(store, 'seed_version');
      if (savedVersion === DbHelper.SEED_VERSION) {
        return;
      }
      const raw: Uint8Array = context.resourceManager.getRawFileContentSync('sites_seed.json');
      const text: string = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(raw);
      const parsed: SiteSeedRaw[] = JSON.parse(text) as SiteSeedRaw[];
      const valid: SiteSeedRaw[] = [];
      for (let i = 0; i < parsed.length; i++) {
        const s: SiteSeedRaw = parsed[i];
        if (typeof s.name === 'string' && s.name !== '' &&
          typeof s.era === 'string' && s.era !== '' &&
          typeof s.city === 'string' && s.city !== '') {
          valid.push(s);
        }
      }
      store.beginTransaction();
      try {
        const sql: string = `INSERT OR REPLACE INTO sites
          (id, name, era, type, city, lng, lat, intro, archaeology, events,
           poems, tourism, images, search_text)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`;
        for (let i = 0; i < valid.length; i++) {
          const s: SiteSeedRaw = valid[i];
          const args: relationalStore.ValueType[] = [
            i + 1, s.name, s.era,
            typeof s.type === 'string' ? s.type : '',
            s.city,
            typeof s.lng === 'number' ? s.lng : 0,
            typeof s.lat === 'number' ? s.lat : 0,
            typeof s.intro === 'string' ? s.intro : '',
            typeof s.archaeology === 'string' ? s.archaeology : '',
            typeof s.events === 'string' ? s.events : '',
            typeof s.poems === 'string' ? s.poems : '',
            typeof s.tourism === 'string' ? s.tourism : '',
            Array.isArray(s.images) ? s.images.join(',') : '',
            s.name + (typeof s.intro === 'string' ? s.intro : '') +
              (typeof s.archaeology === 'string' ? s.archaeology : '')
          ];
          await store.executeSql(sql, args);
        }
        await store.executeSql(
          `INSERT OR REPLACE INTO app_meta (key, value) VALUES ('seed_version', ?)`,
          [DbHelper.SEED_VERSION]);
        store.commit();
        hilog.info(0x0000, TAG, 'seeded %{public}d sites (version %{public}s)',
          valid.length, DbHelper.SEED_VERSION);
      } catch (error) {
        store.rollBack();
        hilog.error(0x0000, TAG, 'seed transaction rolled back: %{public}s', JSON.stringify(error));
      }
    } catch (error) {
      hilog.error(0x0000, TAG, 'seedSites failed: %{public}s', JSON.stringify(error));
    }
  }
}

export class SyncHolder {
  private static instancePromise: Promise<SyncService> | undefined = undefined;
  private static pendingBeforeInit: number = 0;

  public static get(context: common.Context): Promise<SyncService> {
    const existing: Promise<SyncService> | undefined = SyncHolder.instancePromise;
    if (existing !== undefined) {
      return existing;
    }
    const created: Promise<SyncService> = SyncHolder.create(context);
    SyncHolder.instancePromise = created;
    return created;
  }

  private static async create(context: common.Context): Promise<SyncService> {
    const store: relationalStore.RdbStore = await DbHelper.getRdbStore(context);
    const svc: SyncService = new SyncService(store);
    await svc.init();
    const queued: number = SyncHolder.pendingBeforeInit;
    for (let i = 0; i < queued; i++) {
      svc.notifyLocalChange();
    }
    SyncHolder.pendingBeforeInit = 0;
    return svc;
  }

  public static notifyLocalChange(): void {
    const promise: Promise<SyncService> | undefined = SyncHolder.instancePromise;
    if (promise !== undefined) {
      promise.then((svc: SyncService): void => {
        svc.notifyLocalChange();
      }).catch((): void => {
      });
      return;
    }
    SyncHolder.pendingBeforeInit++;
  }
}
