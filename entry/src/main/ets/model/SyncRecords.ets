/**
 * 云端同步记录（记录级 LWW，时间戳为 epoch 毫秒）。
 * deleted=true 表示删除墓碑；离线操作在重连后按 updated_at 新者胜合并。
 */

export interface SyncFavoriteRecord {
  siteId: number;
  createdAtMs: number;
  updatedAtMs: number;
  deleted: boolean;
  tags: string[];
}

export interface SyncLooseTagRecord {
  name: string;
  updatedAtMs: number;
  deleted: boolean;
}

export interface SyncThemeRecord {
  clientId: string;
  name: string;
  desc: string;
  sites: number[];
  updatedAtMs: number;
  deleted: boolean;
}

export interface SyncNotificationDeleteRecord {
  announcementId: number;
  updatedAtMs: number;
}
