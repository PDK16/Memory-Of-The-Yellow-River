import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { connection } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { DbHelper } from '../repository/DbHelper';
import { UserDataRepository } from '../repository/UserDataRepository';
import { ThemeRepository } from '../repository/ThemeRepository';
import { AuthService } from './AuthService';
import { CloudBizService, AiChatMessage } from './CloudBizService';
import { SyncNotificationDeleteRecord } from '../model/SyncRecords';

const TAG = 'CloudSyncService';
const NOTIFICATION_PREF_STORE = 'notification_center';
const NOTIFICATION_DELETED_KEY = 'deleted_records';
const LEGACY_DELETED_IDS_KEY = 'deleted_ids';

export type SyncPullResult = 'notLoggedIn' | 'offline' | 'applied';

interface NotificationDeleteRaw {
  announcementId?: number;
  updatedAtMs?: number;
}

/**
 * 云端同步编排（记录级 LWW，updated_at 为 epoch 毫秒）：
 * 收藏（含内嵌标签、删除墓碑）/ 图谱主题 / 通知删除状态按账号同步到服务器。
 * 离线时的本地操作保留较新的 updated_at，联网后 syncAll 全量拉合并 + 推送补传。
 * 未登录时所有操作静默跳过（本地数据照常可用）。
 */
export class CloudSyncService {
  private static pushingFavorites: boolean = false;
  private static pushingThemes: boolean = false;
  private static syncingNotifications: boolean = false;
  private static netConn: connection.NetConnection | undefined = undefined;
  private static networkSyncScheduled: boolean = false;
  private static lastFullSyncAt: number = 0;
  private static authSvc: AuthService = new AuthService();
  private static cloudSvc: CloudBizService = new CloudBizService();

  /**
   * 全量同步入口：收藏 / 图谱 / 通知删除状态（登录后、网络恢复、回到主页时调用）。
   * 默认 60 秒节流；force=true 时立即执行（登录成功后）。
   */
  static async syncAll(context: common.Context, force: boolean = false): Promise<void> {
    const now: number = Date.now();
    if (!force && now - CloudSyncService.lastFullSyncAt < 60000) {
      return;
    }
    CloudSyncService.lastFullSyncAt = now;
    await CloudSyncService.syncFavorites(context);
    await CloudSyncService.syncThemes(context);
    await CloudSyncService.syncNotifications(context);
  }

  /** 收藏数据集完整同步：拉取云端记录 → 本地 LWW 合并 → 推送本地较新记录。 */
  static async syncFavorites(context: common.Context): Promise<SyncPullResult> {
    try {
      const saved = await CloudSyncService.authSvc.loadSaved(context);
      if (saved === undefined) {
        return 'notLoggedIn';
      }
      const payload = await CloudSyncService.cloudSvc.fetchFavoriteRecords(saved.token);
      if (payload === undefined) {
        return 'offline';
      }
      const store = await DbHelper.getRdbStore(context);
      const repo: UserDataRepository = new UserDataRepository(store);
      await repo.mergeCloudFavorites(payload.favorites);
      await repo.mergeCloudLooseTags(payload.looseTags);
      const favorites = await repo.buildFavoriteRecords();
      const looseTags = await repo.buildLooseTagRecords();
      const ok: boolean = await CloudSyncService.cloudSvc
        .uploadFavoriteRecords(saved.token, favorites, looseTags);
      hilog.info(0x0000, TAG, 'syncFavorites push ok=%{public}s', ok ? 'true' : 'false');
      return 'applied';
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'syncFavorites failed: %{public}s', JSON.stringify(err));
      return 'offline';
    }
  }

  /** 本地收藏变更后的快速推送（进行中则跳过；失败静默，留待下次全量同步补传）。 */
  static async pushFavorites(context: common.Context): Promise<void> {
    if (CloudSyncService.pushingFavorites) {
      return;
    }
    CloudSyncService.pushingFavorites = true;
    try {
      const saved = await CloudSyncService.authSvc.loadSaved(context);
      if (saved === undefined) {
        return;
      }
      const store = await DbHelper.getRdbStore(context);
      const repo: UserDataRepository = new UserDataRepository(store);
      const favorites = await repo.buildFavoriteRecords();
      const looseTags = await repo.buildLooseTagRecords();
      const ok: boolean = await CloudSyncService.cloudSvc
        .uploadFavoriteRecords(saved.token, favorites, looseTags);
      hilog.info(0x0000, TAG, 'pushFavorites ok=%{public}s', ok ? 'true' : 'false');
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'pushFavorites failed: %{public}s', JSON.stringify(err));
    } finally {
      CloudSyncService.pushingFavorites = false;
    }
  }

  /** 收藏页进入时调用（保留旧名）：等价于收藏数据集完整同步。 */
  static async pullFavorites(context: common.Context): Promise<SyncPullResult> {
    return CloudSyncService.syncFavorites(context);
  }

  /** 图谱数据集完整同步：拉取云端主题记录 → 本地 LWW 合并 → 推送本地较新记录。 */
  static async syncThemes(context: common.Context): Promise<SyncPullResult> {
    try {
      const saved = await CloudSyncService.authSvc.loadSaved(context);
      if (saved === undefined) {
        return 'notLoggedIn';
      }
      const records = await CloudSyncService.cloudSvc.fetchThemeRecords(saved.token);
      if (records === undefined) {
        return 'offline';
      }
      const store = await DbHelper.getRdbStore(context);
      const repo: ThemeRepository = new ThemeRepository(store);
      await repo.mergeCloudThemes(records);
      const localRecords = await repo.buildThemeRecords();
      const ok: boolean = await CloudSyncService.cloudSvc
        .uploadThemeRecords(saved.token, localRecords);
      hilog.info(0x0000, TAG, 'syncThemes push ok=%{public}s', ok ? 'true' : 'false');
      return 'applied';
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'syncThemes failed: %{public}s', JSON.stringify(err));
      return 'offline';
    }
  }

  /** 本地图谱变更后的快速推送（进行中则跳过；失败静默，留待下次全量同步补传）。 */
  static async pushThemes(context: common.Context): Promise<void> {
    if (CloudSyncService.pushingThemes) {
      return;
    }
    CloudSyncService.pushingThemes = true;
    try {
      const saved = await CloudSyncService.authSvc.loadSaved(context);
      if (saved === undefined) {
        return;
      }
      const store = await DbHelper.getRdbStore(context);
      const repo: ThemeRepository = new ThemeRepository(store);
      const localRecords = await repo.buildThemeRecords();
      const ok: boolean = await CloudSyncService.cloudSvc
        .uploadThemeRecords(saved.token, localRecords);
      hilog.info(0x0000, TAG, 'pushThemes ok=%{public}s', ok ? 'true' : 'false');
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'pushThemes failed: %{public}s', JSON.stringify(err));
    } finally {
      CloudSyncService.pushingThemes = false;
    }
  }

  /** 拉取云端 AI 对话历史（未登录/失败返回 undefined）。 */
  static async pullChatHistory(context: common.Context): Promise<AiChatMessage[] | undefined> {
    try {
      const saved = await CloudSyncService.authSvc.loadSaved(context);
      if (saved === undefined) {
        return undefined;
      }
      return await CloudSyncService.cloudSvc.fetchChatHistory(saved.token);
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'pullChatHistory failed: %{public}s', JSON.stringify(err));
      return undefined;
    }
  }

  /** 上传 AI 对话历史到云端（未登录/失败静默跳过）。 */
  static async pushChatHistory(context: common.Context,
    messages: AiChatMessage[]): Promise<void> {
    try {
      const saved = await CloudSyncService.authSvc.loadSaved(context);
      if (saved === undefined) {
        return;
      }
      const ok: boolean =
        await CloudSyncService.cloudSvc.uploadChatHistory(saved.token, messages);
      hilog.info(0x0000, TAG, 'pushChatHistory ok=%{public}s', ok ? 'true' : 'false');
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'pushChatHistory failed: %{public}s', JSON.stringify(err));
    }
  }

  /** 读取本地已删除通知记录（兼容迁移旧 deleted_ids 数组格式）。 */
  static async loadNotificationDeletes(
    context: common.Context): Promise<SyncNotificationDeleteRecord[]> {
    try {
      const pref: preferences.Preferences =
        await preferences.getPreferences(context, NOTIFICATION_PREF_STORE);
      const recordsRaw: preferences.ValueType =
        await pref.get(NOTIFICATION_DELETED_KEY, '[]');
      let raw: string = '[]';
      if (typeof recordsRaw === 'string') {
        raw = recordsRaw;
      }
      if (raw !== '[]') {
        return CloudSyncService.parseNotificationDeletes(raw);
      }
      // 旧格式迁移：deleted_ids 数组 → 记录（时间戳 0）
      const legacyRaw: preferences.ValueType =
        await pref.get(LEGACY_DELETED_IDS_KEY, '[]');
      let legacy: string = '[]';
      if (typeof legacyRaw === 'string') {
        legacy = legacyRaw;
      }
      const ids: number[] = JSON.parse(legacy) as number[];
      const records: SyncNotificationDeleteRecord[] = [];
      for (let i = 0; i < ids.length; i++) {
        if (typeof ids[i] === 'number') {
          records.push({ announcementId: ids[i], updatedAtMs: 0 });
        }
      }
      return records;
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'loadNotificationDeletes failed: %{public}s', JSON.stringify(err));
      return [];
    }
  }

  /** 保存本地已删除通知记录。 */
  static async saveNotificationDeletes(context: common.Context,
    records: SyncNotificationDeleteRecord[]): Promise<void> {
    try {
      const pref: preferences.Preferences =
        await preferences.getPreferences(context, NOTIFICATION_PREF_STORE);
      await pref.put(NOTIFICATION_DELETED_KEY, JSON.stringify(records));
      await pref.flush();
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'saveNotificationDeletes failed: %{public}s', JSON.stringify(err));
    }
  }

  /** 记录一条通知删除（本地持久化 + 尽力推送云端）。 */
  static async recordNotificationDelete(context: common.Context,
    announcementId: number): Promise<void> {
    const ids: number[] = [announcementId];
    await CloudSyncService.recordNotificationDeletes(context, ids);
  }

  /** 批量记录通知删除（本地持久化 + 尽力推送云端）。 */
  static async recordNotificationDeletes(context: common.Context,
    announcementIds: number[]): Promise<void> {
    const records: SyncNotificationDeleteRecord[] =
      await CloudSyncService.loadNotificationDeletes(context);
    const now: number = Date.now();
    for (let i = 0; i < announcementIds.length; i++) {
      const targetId: number = announcementIds[i];
      let found = false;
      for (let j = 0; j < records.length; j++) {
        if (records[j].announcementId === targetId) {
          records[j].updatedAtMs = now;
          found = true;
          break;
        }
      }
      if (!found) {
        records.push({ announcementId: targetId, updatedAtMs: now });
      }
    }
    await CloudSyncService.saveNotificationDeletes(context, records);
    await CloudSyncService.pushNotificationDeletes(context);
  }

  /** 通知删除状态完整同步：云端拉取 → 并集合并 → 本地保存 → 推送。 */
  static async syncNotifications(context: common.Context): Promise<void> {
    if (CloudSyncService.syncingNotifications) {
      return;
    }
    CloudSyncService.syncingNotifications = true;
    try {
      const saved = await CloudSyncService.authSvc.loadSaved(context);
      if (saved === undefined) {
        return;
      }
      const local: SyncNotificationDeleteRecord[] =
        await CloudSyncService.loadNotificationDeletes(context);
      const cloud: SyncNotificationDeleteRecord[] | undefined =
        await CloudSyncService.cloudSvc.fetchNotificationDeletes(saved.token);
      if (cloud === undefined) {
        if (local.length > 0) {
          await CloudSyncService.cloudSvc.uploadNotificationDeletes(saved.token, local);
        }
        return;
      }
      const merged: SyncNotificationDeleteRecord[] =
        CloudSyncService.mergeDeleteRecords(local, cloud);
      await CloudSyncService.saveNotificationDeletes(context, merged);
      if (merged.length > 0) {
        await CloudSyncService.cloudSvc.uploadNotificationDeletes(saved.token, merged);
      }
      hilog.info(0x0000, TAG, 'syncNotifications merged=%{public}d', merged.length);
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'syncNotifications failed: %{public}s', JSON.stringify(err));
    } finally {
      CloudSyncService.syncingNotifications = false;
    }
  }

  /** 网络恢复监听：netAvailable 后延迟 3 秒触发全量同步（去抖）。 */
  static ensureNetworkWatch(context: common.Context): void {
    if (CloudSyncService.netConn !== undefined) {
      return;
    }
    try {
      const conn: connection.NetConnection = connection.createNetConnection();
      conn.on('netAvailable', (): void => {
        hilog.info(0x0000, TAG, 'netAvailable -> schedule syncAll');
        if (CloudSyncService.networkSyncScheduled) {
          return;
        }
        CloudSyncService.networkSyncScheduled = true;
        setTimeout((): void => {
          CloudSyncService.networkSyncScheduled = false;
          CloudSyncService.syncAll(context).catch((): void => {
          });
        }, 3000);
      });
      conn.register((error: BusinessError): void => {
        if (error) {
          hilog.warn(0x0000, TAG, 'net register failed: %{public}s', JSON.stringify(error));
          CloudSyncService.netConn = undefined;
        }
      });
      CloudSyncService.netConn = conn;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'ensureNetworkWatch failed: %{public}s', JSON.stringify(error));
    }
  }

  private static async pushNotificationDeletes(context: common.Context): Promise<void> {
    try {
      const saved = await CloudSyncService.authSvc.loadSaved(context);
      if (saved === undefined) {
        return;
      }
      const records: SyncNotificationDeleteRecord[] =
        await CloudSyncService.loadNotificationDeletes(context);
      if (records.length === 0) {
        return;
      }
      await CloudSyncService.cloudSvc.uploadNotificationDeletes(saved.token, records);
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'pushNotificationDeletes failed: %{public}s', JSON.stringify(err));
    }
  }

  private static parseNotificationDeletes(raw: string): SyncNotificationDeleteRecord[] {
    const parsed: NotificationDeleteRaw[] = JSON.parse(raw) as NotificationDeleteRaw[];
    const records: SyncNotificationDeleteRecord[] = [];
    for (let i = 0; i < parsed.length; i++) {
      const item: NotificationDeleteRaw = parsed[i];
      if (typeof item.announcementId === 'number' && typeof item.updatedAtMs === 'number') {
        records.push({ announcementId: item.announcementId, updatedAtMs: item.updatedAtMs });
      }
    }
    return records;
  }

  private static mergeDeleteRecords(a: SyncNotificationDeleteRecord[],
    b: SyncNotificationDeleteRecord[]): SyncNotificationDeleteRecord[] {
    const merged: SyncNotificationDeleteRecord[] = [];
    for (let i = 0; i < a.length; i++) {
      merged.push(a[i]);
    }
    for (let i = 0; i < b.length; i++) {
      let found = false;
      for (let j = 0; j < merged.length; j++) {
        if (merged[j].announcementId === b[i].announcementId) {
          if (b[i].updatedAtMs > merged[j].updatedAtMs) {
            merged[j] = b[i];
          }
          found = true;
          break;
        }
      }
      if (!found) {
        merged.push(b[i]);
      }
    }
    merged.sort((x: SyncNotificationDeleteRecord, y: SyncNotificationDeleteRecord): number =>
      x.announcementId - y.announcementId);
    return merged;
  }
}
