import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SERVER_BASE } from '../common/constants/Constants';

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

export interface PurchaseResult {
  outcome: string; // 'ok' | 'needLogin' | 'networkError'
  membership: MembershipInfo | null;
}

/**
 * 本地兜底公告（与 server/db/seed.sql 保持一致）。
 * 服务器不可达时首页公告栏回退到该列表，保证模块离线可见。
 */
export const DEFAULT_ANNOUNCEMENTS: AnnouncementInfo[] = [
  {
    id: 1,
    title: '欢迎使用黄河记忆',
    content: '黄河记忆带你纵览仰韶至宋代 35 处黄河流域遗址，支持收藏、笔记与知识图谱。当前为首个云端增强版本。',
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

/**
 * 云端业务接口封装：公告 / VIP 套餐与会员 / AI 推荐。
 * 所有失败路径都返回空值，由页面回退到本地数据或提示离线。
 */
export class CloudBizService {
  private async request(path: string, method: http.RequestMethod, token: string,
    body: string): Promise<http.HttpResponse | undefined> {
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
        readTimeout: 5000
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
      http.RequestMethod.POST, '', body);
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
}
