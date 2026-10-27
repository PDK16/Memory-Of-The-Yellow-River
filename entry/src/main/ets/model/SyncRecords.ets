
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
