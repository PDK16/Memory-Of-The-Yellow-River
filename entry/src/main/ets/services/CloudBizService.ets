import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SERVER_BASE } from '../common/constants/Constants';
import { SyncFavoriteRecord, SyncLooseTagRecord, SyncThemeRecord,
  SyncNotificationDeleteRecord } from '../model/SyncRecords';

const TAG = 'CloudBizService';

export interface AnnouncementInfo {
  id: number;
  title: string;
  content: string;
  publishAt: string;
}

export interface VipPlanInfo {
  id: number;
  name: string;
  price: number;
  durationDays: number;
  benefits: string;
}

export interface MembershipInfo {
  planName: string;
  expireAt: string;
  active: boolean;
}

export interface CloudRecommendInfo {
  siteId: number;
  name: string;
  era: string;
  reason: string;
}

export interface AiChatMessage {
  role: string; // 'user' | 'assistant'
  content: string;
}

export interface AiChatResult {
  ok: boolean;
  reply: string;
  reason: string;
}

export interface GuideModerationResult {
  status: string; // 'pass' | 'block' | 'unavailable'
  reason: string;
}

export interface PurchaseResult {
  outcome: string; // 'ok' | 'needLogin' | 'networkError'
  membership: MembershipInfo | null;
}

export interface FavoriteRecordsPayload {
  favorites: SyncFavoriteRecord[];
  looseTags: SyncLooseTagRecord[];
}

/**
 * 本地兜底公告（与 server/db/seed.sql 保持一致）。
 * 服务器不可达时首页公告栏回退到该列表，保证模块离线可见。
 */
export const DEFAULT_ANNOUNCEMENTS: AnnouncementInfo[] = [
  {
    id: 1,
    title: '欢迎使用豫河文脉',
    content: '豫河文脉带你纵览仰韶至宋代 35 处黄河流域遗址，支持收藏、笔记与知识图谱。当前为首个云端增强版本。',
    publishAt: '2026-10-01 09:00:00'
  },
  {
    id: 2,
    title: '3D 数字孪生场景全新升级',
    content: '基于真实 GeoJSON 河道数据重新生成 3D 地形，新增年代配色遗址方位柱，欢迎进入数字孪生空间体验沉浸漫游。',
    publishAt: '2026-10-07 10:00:00'
  },
  {
    id: 3,
    title: '数据来源与版权说明',
    content: '遗址数据、河道 GeoJSON 与图片素材的来源及许可详见「设置-数据来源」页面。',
    publishAt: '2026-09-20 12:00:00'
  }
];

interface AnnouncementRaw {
  id?: number;
  title?: string;
  content?: string;
  publish_at?: string;
}

interface VipPlanRaw {
  id?: number;
  name?: string;
  price?: number;
  duration_days?: number;
  benefits?: string;
}

interface MembershipRaw {
  plan_name?: string;
  start_at?: string;
  expire_at?: string;
  active?: boolean;
}

interface RecommendItemRaw {
  site_id?: number;
  name?: string;
  era?: string;
  reason?: string;
}

interface RecommendRaw {
  engine?: string;
  items?: RecommendItemRaw[];
}

interface AiChatReplyRaw {
  reply?: string;
  engine?: string;
}

interface GuideModerationRaw {
  passed?: boolean;
  reason?: string;
}

interface SyncFavoriteRaw {
  site_id?: number;
  created_at_ms?: number;
  updated_at_ms?: number;
  deleted?: boolean;
  tags?: string[];
}

interface SyncLooseTagRaw {
  name?: string;
  updated_at_ms?: number;
  deleted?: boolean;
}

interface SyncFavoritesRaw {
  favorites?: SyncFavoriteRaw[];
  loose_tags?: SyncLooseTagRaw[];
}

interface SyncThemeRaw {
  client_id?: string;
  name?: string;
  description?: string;
  sites?: number[];
  updated_at_ms?: number;
  deleted?: boolean;
}

interface SyncThemesRaw {
  themes?: SyncThemeRaw[];
}

interface SyncNotificationDeleteRaw {
  announcement_id?: number;
  updated_at_ms?: number;
}

interface SyncNotificationDeletesRaw {
  deleted?: SyncNotificationDeleteRaw[];
}

interface ChatHistoryMessageRaw {
  role?: string;
  content?: string;
}

interface ChatHistoryRaw {
  messages?: ChatHistoryMessageRaw[];
}

/**
 * 云端业务接口封装：公告 / VIP 套餐与会员 / AI 推荐。
 * 所有失败路径都返回空值，由页面回退到本地数据或提示离线。
 */
export class CloudBizService {
  private async request(path: string, method: http.RequestMethod, token: string,
    body: string, timeoutMs: number = 5000): Promise<http.HttpResponse | undefined> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const headers: Record<string, string> = { 'Content-Type': 'application/json' };
      if (token !== '') {
        headers['Authorization'] = 'Bearer ' + token;
      }
      const options: http.HttpRequestOptions = {
        method: method,
        header: headers,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 5000,
        readTimeout: timeoutMs
      };
      if (body !== '') {
        options.extraData = body;
      }
      return await client.request(SERVER_BASE + path, options);
    } catch (error) {
      hilog.warn(0x0000, TAG, 'request %{public}s failed: %{public}s', path, JSON.stringify(error));
      return undefined;
    } finally {
      client.destroy();
    }
  }

  async fetchAnnouncements(): Promise<AnnouncementInfo[]> {
    const resp: http.HttpResponse | undefined = await this.request('/announcements',
      http.RequestMethod.GET, '', '');
    if (resp === undefined || resp.responseCode !== 200) {
      return [];
    }
    try {
      const parsed: AnnouncementRaw[] = JSON.parse(resp.result as string) as AnnouncementRaw[];
      const list: AnnouncementInfo[] = [];
      for (let i = 0; i < parsed.length; i++) {
        const raw: AnnouncementRaw = parsed[i];
        if (typeof raw.id !== 'number' || typeof raw.title !== 'string' ||
          typeof raw.content !== 'string') {
          continue;
        }
        const item: AnnouncementInfo = {
          id: raw.id,
          title: raw.title,
          content: raw.content,
          publishAt: typeof raw.publish_at === 'string' ? raw.publish_at : ''
        };
        list.push(item);
      }
      return list;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'announcements parse failed: %{public}s', JSON.stringify(error));
      return [];
    }
  }

  async fetchVipPlans(): Promise<VipPlanInfo[]> {
    const resp: http.HttpResponse | undefined = await this.request('/vip/plans',
      http.RequestMethod.GET, '', '');
    if (resp === undefined || resp.responseCode !== 200) {
      return [];
    }
    try {
      const parsed: VipPlanRaw[] = JSON.parse(resp.result as string) as VipPlanRaw[];
      const list: VipPlanInfo[] = [];
      for (let i = 0; i < parsed.length; i++) {
        const raw: VipPlanRaw = parsed[i];
        if (typeof raw.id !== 'number' || typeof raw.name !== 'string' ||
          typeof raw.price !== 'number' || typeof raw.duration_days !== 'number') {
          continue;
        }
        const plan: VipPlanInfo = {
          id: raw.id,
          name: raw.name,
          price: raw.price,
          durationDays: raw.duration_days,
          benefits: typeof raw.benefits === 'string' ? raw.benefits : '[]'
        };
        list.push(plan);
      }
      return list;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'vip plans parse failed: %{public}s', JSON.stringify(error));
      return [];
    }
  }

  async fetchMembership(token: string): Promise<MembershipInfo | undefined> {
    const resp: http.HttpResponse | undefined = await this.request('/vip/me',
      http.RequestMethod.GET, token, '');
    if (resp === undefined || resp.responseCode !== 200) {
      return undefined;
    }
    try {
      const raw: MembershipRaw = JSON.parse(resp.result as string) as MembershipRaw;
      if (typeof raw.plan_name !== 'string' || typeof raw.expire_at !== 'string' ||
        typeof raw.active !== 'boolean') {
        return undefined;
      }
      const info: MembershipInfo = {
        planName: raw.plan_name,
        expireAt: raw.expire_at,
        active: raw.active
      };
      return info;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'membership parse failed: %{public}s', JSON.stringify(error));
      return undefined;
    }
  }

  async purchasePlan(token: string, planId: number): Promise<PurchaseResult> {
    const body: string = JSON.stringify({ plan_id: planId });
    const resp: http.HttpResponse | undefined = await this.request('/vip/purchase',
      http.RequestMethod.POST, token, body);
    if (resp === undefined) {
      const failed: PurchaseResult = { outcome: 'networkError', membership: null };
      return failed;
    }
    if (resp.responseCode === 401) {
      const needLogin: PurchaseResult = { outcome: 'needLogin', membership: null };
      return needLogin;
    }
    if (resp.responseCode !== 200) {
      const failed: PurchaseResult = { outcome: 'networkError', membership: null };
      return failed;
    }
    try {
      const raw: MembershipRaw = JSON.parse(resp.result as string) as MembershipRaw;
      if (typeof raw.plan_name !== 'string' || typeof raw.expire_at !== 'string') {
        const failed: PurchaseResult = { outcome: 'networkError', membership: null };
        return failed;
      }
      const info: MembershipInfo = {
        planName: raw.plan_name,
        expireAt: raw.expire_at,
        active: typeof raw.active === 'boolean' ? raw.active : true
      };
      const ok: PurchaseResult = { outcome: 'ok', membership: info };
      return ok;
    } catch (error) {
      const failed: PurchaseResult = { outcome: 'networkError', membership: null };
      return failed;
    }
  }

  /**
   * 云端 AI 推荐（Mimo 大模型）。服务端未配置或失败时返回空数组，
   * 调用方回退本地 Jaccard+余弦推荐。
   */
  async fetchCloudRecommend(likedSiteIds: number[], topN: number): Promise<CloudRecommendInfo[]> {
    const body: string = JSON.stringify({ liked_site_ids: likedSiteIds, top_n: topN });
    const resp: http.HttpResponse | undefined = await this.request('/recommend',
      http.RequestMethod.POST, '', body, 30000);
    if (resp === undefined || resp.responseCode !== 200) {
      hilog.info(0x0000, TAG, 'cloud recommend unavailable, http=%{public}d',
        resp === undefined ? -1 : resp.responseCode);
      return [];
    }
    try {
      const parsed: RecommendRaw = JSON.parse(resp.result as string) as RecommendRaw;
      const rawItems: RecommendItemRaw[] = parsed.items === undefined ? [] : parsed.items;
      const list: CloudRecommendInfo[] = [];
      for (let i = 0; i < rawItems.length; i++) {
        const raw: RecommendItemRaw = rawItems[i];
        if (typeof raw.site_id !== 'number' || typeof raw.name !== 'string') {
          continue;
        }
        const item: CloudRecommendInfo = {
          siteId: raw.site_id,
          name: raw.name,
          era: typeof raw.era === 'string' ? raw.era : '',
          reason: typeof raw.reason === 'string' ? raw.reason : ''
        };
        list.push(item);
      }
      return list;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'recommend parse failed: %{public}s', JSON.stringify(error));
      return [];
    }
  }

  /**
   * AI 遗址问答（MiMo 大模型）。LLM 响应较慢，
   * 独立请求并将读超时放宽到 60 秒。
   */
  async aiChat(history: AiChatMessage[]): Promise<AiChatResult> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const body: string = JSON.stringify({ messages: history });
      const resp: http.HttpResponse = await client.request(SERVER_BASE + '/ai/chat', {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' } as Record<string, string>,
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 8000,
        readTimeout: 60000
      });
      if (resp.responseCode === 503) {
        return { ok: false, reply: '', reason: 'AI 服务未配置，暂时无法使用' };
      }
      if (resp.responseCode !== 200) {
        return { ok: false, reply: '', reason: 'AI 服务暂时不可用，请稍后重试' };
      }
      const raw: AiChatReplyRaw = JSON.parse(resp.result as string) as AiChatReplyRaw;
      if (typeof raw.reply !== 'string' || raw.reply === '') {
        return { ok: false, reply: '', reason: 'AI 未返回有效回复' };
      }
      return { ok: true, reply: raw.reply, reason: '' };
    } catch (error) {
      hilog.warn(0x0000, TAG, 'aiChat failed: %{public}s', JSON.stringify(error));
      return { ok: false, reply: '', reason: '网络异常，请稍后重试' };
    } finally {
      client.destroy();
    }
  }

  /**
   * 攻略发布前 AI 内容审核（POST /ai/moderate，MiMo 大模型）。
   * 返回 'pass'（通过）/ 'block'（不合规或失实，reason 为具体原因）/
   * 'unavailable'（服务不可达或 AI 未配置，调用方自行决定放行策略）。
   */
  async moderateGuide(title: string, content: string): Promise<GuideModerationResult> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const body: string = JSON.stringify({ title: title, content: content });
      const resp: http.HttpResponse = await client.request(SERVER_BASE + '/ai/moderate', {
        method: http.RequestMethod.POST,
        header: { 'Content-Type': 'application/json' } as Record<string, string>,
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 8000,
        readTimeout: 45000
      });
      if (resp.responseCode !== 200) {
        return { status: 'unavailable', reason: '' };
      }
      const raw: GuideModerationRaw = JSON.parse(resp.result as string) as GuideModerationRaw;
      if (raw.passed === true) {
        return { status: 'pass', reason: '' };
      }
      if (raw.passed === false) {
        const reason: string =
          typeof raw.reason === 'string' && raw.reason !== '' ? raw.reason : '内容不符合发布规范';
        return { status: 'block', reason: reason };
      }
      return { status: 'unavailable', reason: '' };
    } catch (error) {
      hilog.warn(0x0000, TAG, 'moderateGuide failed: %{public}s', JSON.stringify(error));
      return { status: 'unavailable', reason: '' };
    } finally {
      client.destroy();
    }
  }

  /**
   * 云端同步（LWW）：拉取当前账号的收藏记录（含内嵌标签、删除墓碑）与独立标签记录。
   * 未登录、网络失败或响应异常时返回 undefined。
   */
  async fetchFavoriteRecords(token: string): Promise<FavoriteRecordsPayload | undefined> {
    if (token === '') {
      return undefined;
    }
    const resp: http.HttpResponse | undefined = await this.request('/sync/favorites',
      http.RequestMethod.GET, token, '');
    if (resp === undefined || resp.responseCode !== 200) {
      return undefined;
    }
    try {
      const raw: SyncFavoritesRaw = JSON.parse(resp.result as string) as SyncFavoritesRaw;
      const favorites: SyncFavoriteRecord[] = [];
      const rawFavs: SyncFavoriteRaw[] = raw.favorites === undefined ? [] : raw.favorites;
      for (let i = 0; i < rawFavs.length; i++) {
        const item: SyncFavoriteRaw = rawFavs[i];
        if (typeof item.site_id !== 'number' || typeof item.updated_at_ms !== 'number') {
          continue;
        }
        const tags: string[] = [];
        const rawTags: string[] = item.tags === undefined ? [] : item.tags;
        for (let j = 0; j < rawTags.length; j++) {
          if (typeof rawTags[j] === 'string' && rawTags[j] !== '') {
            tags.push(rawTags[j]);
          }
        }
        const record: SyncFavoriteRecord = {
          siteId: item.site_id,
          createdAtMs: typeof item.created_at_ms === 'number' ? item.created_at_ms : 0,
          updatedAtMs: item.updated_at_ms,
          deleted: item.deleted === true,
          tags: tags
        };
        favorites.push(record);
      }
      const looseTags: SyncLooseTagRecord[] = [];
      const rawLoose: SyncLooseTagRaw[] = raw.loose_tags === undefined ? [] : raw.loose_tags;
      for (let i = 0; i < rawLoose.length; i++) {
        const item: SyncLooseTagRaw = rawLoose[i];
        if (typeof item.name !== 'string' || typeof item.updated_at_ms !== 'number') {
          continue;
        }
        const record: SyncLooseTagRecord = {
          name: item.name,
          updatedAtMs: item.updated_at_ms,
          deleted: item.deleted === true
        };
        looseTags.push(record);
      }
      const payload: FavoriteRecordsPayload = { favorites: favorites, looseTags: looseTags };
      return payload;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'favorite records parse failed: %{public}s', JSON.stringify(error));
      return undefined;
    }
  }

  /** 云端同步（LWW）：上传收藏与独立标签记录（服务端按 updated_at 合并）。 */
  async uploadFavoriteRecords(token: string, favorites: SyncFavoriteRecord[],
    looseTags: SyncLooseTagRecord[]): Promise<boolean> {
    if (token === '') {
      return false;
    }
    const favRaw: SyncFavoriteRaw[] = [];
    for (let i = 0; i < favorites.length; i++) {
      const r: SyncFavoriteRecord = favorites[i];
      const item: SyncFavoriteRaw = {
        site_id: r.siteId,
        created_at_ms: r.createdAtMs,
        updated_at_ms: r.updatedAtMs,
        deleted: r.deleted,
        tags: r.tags
      };
      favRaw.push(item);
    }
    const looseRaw: SyncLooseTagRaw[] = [];
    for (let i = 0; i < looseTags.length; i++) {
      const r: SyncLooseTagRecord = looseTags[i];
      const item: SyncLooseTagRaw = {
        name: r.name,
        updated_at_ms: r.updatedAtMs,
        deleted: r.deleted
      };
      looseRaw.push(item);
    }
    const body: string = JSON.stringify({
      favorites: favRaw,
      loose_tags: looseRaw
    });
    const resp: http.HttpResponse | undefined = await this.request('/sync/favorites',
      http.RequestMethod.PUT, token, body);
    return resp !== undefined && resp.responseCode === 200;
  }

  /** 云端同步（LWW）：拉取图谱主题记录（含删除墓碑）。失败返回 undefined。 */
  async fetchThemeRecords(token: string): Promise<SyncThemeRecord[] | undefined> {
    if (token === '') {
      return undefined;
    }
    const resp: http.HttpResponse | undefined = await this.request('/sync/themes',
      http.RequestMethod.GET, token, '');
    if (resp === undefined || resp.responseCode !== 200) {
      return undefined;
    }
    try {
      const raw: SyncThemesRaw = JSON.parse(resp.result as string) as SyncThemesRaw;
      const rawThemes: SyncThemeRaw[] = raw.themes === undefined ? [] : raw.themes;
      const records: SyncThemeRecord[] = [];
      for (let i = 0; i < rawThemes.length; i++) {
        const item: SyncThemeRaw = rawThemes[i];
        if (typeof item.client_id !== 'string' || item.client_id === '' ||
          typeof item.name !== 'string' || typeof item.updated_at_ms !== 'number') {
          continue;
        }
        const sites: number[] = [];
        const rawSites: number[] = item.sites === undefined ? [] : item.sites;
        for (let j = 0; j < rawSites.length; j++) {
          if (typeof rawSites[j] === 'number') {
            sites.push(rawSites[j]);
          }
        }
        const record: SyncThemeRecord = {
          clientId: item.client_id,
          name: item.name,
          desc: typeof item.description === 'string' ? item.description : '',
          sites: sites,
          updatedAtMs: item.updated_at_ms,
          deleted: item.deleted === true
        };
        records.push(record);
      }
      return records;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'theme records parse failed: %{public}s', JSON.stringify(error));
      return undefined;
    }
  }

  /** 云端同步（LWW）：上传图谱主题记录（服务端按 updated_at 合并）。 */
  async uploadThemeRecords(token: string, themes: SyncThemeRecord[]): Promise<boolean> {
    if (token === '') {
      return false;
    }
    const rawList: SyncThemeRaw[] = [];
    for (let i = 0; i < themes.length; i++) {
      const r: SyncThemeRecord = themes[i];
      const item: SyncThemeRaw = {
        client_id: r.clientId,
        name: r.name,
        description: r.desc,
        sites: r.sites,
        updated_at_ms: r.updatedAtMs,
        deleted: r.deleted
      };
      rawList.push(item);
    }
    const body: string = JSON.stringify({ themes: rawList });
    const resp: http.HttpResponse | undefined = await this.request('/sync/themes',
      http.RequestMethod.PUT, token, body);
    return resp !== undefined && resp.responseCode === 200;
  }

  /** 云端同步：拉取已删除通知记录。失败返回 undefined。 */
  async fetchNotificationDeletes(token: string):
    Promise<SyncNotificationDeleteRecord[] | undefined> {
    if (token === '') {
      return undefined;
    }
    const resp: http.HttpResponse | undefined = await this.request('/sync/notifications',
      http.RequestMethod.GET, token, '');
    if (resp === undefined || resp.responseCode !== 200) {
      return undefined;
    }
    try {
      const raw: SyncNotificationDeletesRaw =
        JSON.parse(resp.result as string) as SyncNotificationDeletesRaw;
      const rawList: SyncNotificationDeleteRaw[] =
        raw.deleted === undefined ? [] : raw.deleted;
      const records: SyncNotificationDeleteRecord[] = [];
      for (let i = 0; i < rawList.length; i++) {
        const item: SyncNotificationDeleteRaw = rawList[i];
        if (typeof item.announcement_id !== 'number' ||
          typeof item.updated_at_ms !== 'number') {
          continue;
        }
        records.push({ announcementId: item.announcement_id, updatedAtMs: item.updated_at_ms });
      }
      return records;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'notification deletes parse failed: %{public}s',
        JSON.stringify(error));
      return undefined;
    }
  }

  /** 云端同步：上传已删除通知记录（服务端按 updated_at 合并）。 */
  async uploadNotificationDeletes(token: string,
    records: SyncNotificationDeleteRecord[]): Promise<boolean> {
    if (token === '') {
      return false;
    }
    const rawList: SyncNotificationDeleteRaw[] = [];
    for (let i = 0; i < records.length; i++) {
      rawList.push({
        announcement_id: records[i].announcementId,
        updated_at_ms: records[i].updatedAtMs
      });
    }
    const body: string = JSON.stringify({ deleted: rawList });
    const resp: http.HttpResponse | undefined = await this.request('/sync/notifications',
      http.RequestMethod.PUT, token, body);
    return resp !== undefined && resp.responseCode === 200;
  }

  /** 云端同步：拉取 AI 对话历史。失败返回 undefined。 */
  async fetchChatHistory(token: string): Promise<AiChatMessage[] | undefined> {
    if (token === '') {
      return undefined;
    }
    const resp: http.HttpResponse | undefined = await this.request('/sync/chat',
      http.RequestMethod.GET, token, '');
    if (resp === undefined || resp.responseCode !== 200) {
      return undefined;
    }
    try {
      const raw: ChatHistoryRaw = JSON.parse(resp.result as string) as ChatHistoryRaw;
      const rawMsgs: ChatHistoryMessageRaw[] = raw.messages === undefined ? [] : raw.messages;
      const list: AiChatMessage[] = [];
      for (let i = 0; i < rawMsgs.length; i++) {
        const rawRole: string | undefined = rawMsgs[i].role;
        const rawContent: string | undefined = rawMsgs[i].content;
        if ((rawRole === 'user' || rawRole === 'assistant') &&
          typeof rawContent === 'string' && rawContent !== '') {
          list.push({ role: rawRole, content: rawContent });
        }
      }
      return list;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'chat history parse failed: %{public}s', JSON.stringify(error));
      return undefined;
    }
  }

  /** 云端同步：上传 AI 对话历史（整体覆盖）。 */
  async uploadChatHistory(token: string, messages: AiChatMessage[]): Promise<boolean> {
    if (token === '') {
      return false;
    }
    const rawMsgs: ChatHistoryMessageRaw[] = [];
    for (let i = 0; i < messages.length; i++) {
      rawMsgs.push({ role: messages[i].role, content: messages[i].content });
    }
    const body: string = JSON.stringify({ messages: rawMsgs });
    const resp: http.HttpResponse | undefined = await this.request('/sync/chat',
      http.RequestMethod.PUT, token, body);
    return resp !== undefined && resp.responseCode === 200;
  }
}
