import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { DbHelper } from '../repository/DbHelper';
import { UserDataRepository, LocalSyncBinding } from '../repository/UserDataRepository';
import { AuthService } from './AuthService';
import { CloudBizService, SyncSnapshot, AiChatMessage } from './CloudBizService';

const TAG = 'CloudSyncService';

export type SyncPullResult = 'notLoggedIn' | 'offline' | 'cloudEmpty' | 'applied';

/**
 * 云端同步编排：收藏/标签/AI 对话历史按账号同步到服务器。
 * 未登录时所有操作静默跳过（本地数据照常可用）。
 */
export class CloudSyncService {
  private static pushingFavorites: boolean = false;
  private static authSvc: AuthService = new AuthService();
  private static cloudSvc: CloudBizService = new CloudBizService();

  /** 上传本地收藏/标签快照到云端（已登录时）。重复调用自动合并（进行中则跳过）。 */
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
      const local = await repo.buildSyncSnapshot();
      const snapshot: SyncSnapshot = {
        favorites: [],
        tagNames: local.tagNames,
        bindings: []
      };
      for (let i = 0; i < local.siteIds.length; i++) {
        snapshot.favorites.push({ siteId: local.siteIds[i], createdAt: '' });
      }
      for (let i = 0; i < local.bindings.length; i++) {
        const item: LocalSyncBinding = local.bindings[i];
        snapshot.bindings.push({ tagName: item.tagName, siteId: item.siteId });
      }
      const ok: boolean =
        await CloudSyncService.cloudSvc.uploadSyncSnapshot(saved.token, snapshot);
      hilog.info(0x0000, TAG, 'pushFavorites ok=%{public}s', ok ? 'true' : 'false');
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'pushFavorites failed: %{public}s', JSON.stringify(err));
    } finally {
      CloudSyncService.pushingFavorites = false;
    }
  }

  /**
   * 拉取云端收藏/标签快照并覆盖本地。
   * - applied: 云端数据已应用到本地
   * - cloudEmpty: 云端为空（首次同步，调用方可将本地上传）
   * - offline / notLoggedIn: 不做处理
   */
  static async pullFavorites(context: common.Context): Promise<SyncPullResult> {
    try {
      const saved = await CloudSyncService.authSvc.loadSaved(context);
      if (saved === undefined) {
        return 'notLoggedIn';
      }
      const snapshot: SyncSnapshot | undefined =
        await CloudSyncService.cloudSvc.fetchSyncSnapshot(saved.token);
      if (snapshot === undefined) {
        return 'offline';
      }
      if (snapshot.favorites.length === 0 && snapshot.tagNames.length === 0 &&
        snapshot.bindings.length === 0) {
        return 'cloudEmpty';
      }
      const store = await DbHelper.getRdbStore(context);
      const repo: UserDataRepository = new UserDataRepository(store);
      const bindings: LocalSyncBinding[] = [];
      for (let i = 0; i < snapshot.bindings.length; i++) {
        bindings.push({
          tagName: snapshot.bindings[i].tagName,
          siteId: snapshot.bindings[i].siteId
        });
      }
      const siteIds: number[] = [];
      for (let i = 0; i < snapshot.favorites.length; i++) {
        siteIds.push(snapshot.favorites[i].siteId);
      }
      await repo.applyCloudSnapshot(siteIds, snapshot.tagNames, bindings);
      return 'applied';
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'pullFavorites failed: %{public}s', JSON.stringify(err));
      return 'offline';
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
}
