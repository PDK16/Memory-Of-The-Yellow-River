/**
 * 攻略信息流数据仓库（单例）。
 *
 * 信息流来源：内置预设攻略（离线即可见，其视频在设备联网后加载播放）
 * + 遗迹官方导览视频（服务端 /sites/videos 拉取）+ 用户本地发布内容。
 * 类名与方法的语义与后端接口一一对应（listAll / listFavorited / getById /
 * toggleLike / toggleFavorite / addComment / publishTextGuide / publishVideoGuide），
 * 后续接入后端时仅需把方法内部实现替换为 HTTP 请求，上层页面无需改动。
 */
import { emitter } from '@kit.BasicServicesKit';
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SERVER_BASE } from '../common/constants/Constants';
import {
  EVENT_FAVORITE_CHANGED,
  EVENT_FEED_CHANGED,
  GuideFeedComment,
  GuideFeedItem,
  GuideFeedItemOptions,
  GuideFeedKind
} from '../model/GuideFeed';

const TAG: string = 'GuideFeedStore';

/** 当前登录用户（模拟）：发布攻略 / 发表评论时作为操作者展示 */
const CURRENT_USER_NAME: string = '黄河旅人';
const CURRENT_USER_COLOR: string = '#B45309';

/** 官方账号展示信息（遗迹官方导览视频） */
const OFFICIAL_AUTHOR_NAME: string = '豫河文脉 · 官方';
const OFFICIAL_AUTHOR_COLOR: string = '#B91C1C';
/** 官方条目 id 偏移：与本地/用户发布条目 id（从 1 自增）隔离 */
const OFFICIAL_ID_BASE: number = 100000;
/** 内置预设攻略条目 id 基址：与官方导览条目及本地发布条目隔离 */
const PRESET_ID_BASE: number = 200000;

/** 相册中的可选视频（模拟数据：公网示例视频源，仅用于演示播放，接入后端后替换为业务 CDN 地址） */
export interface MockAlbumVideo {
  name: string;
  url: string;
  durationText: string;
}

export const MOCK_ALBUM_VIDEOS: MockAlbumVideo[] = [
  { name: '示例视频 · 河畔晨雾', url: 'https://media.w3.org/2010/05/sierra/movie.mp4', durationText: '02:05' },
  { name: '示例视频 · 大河奔流', url: 'https://storage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4', durationText: '09:56' },
  { name: '示例视频 · 湿地飞鸟', url: 'https://storage.googleapis.com/gtv-videos-bucket/sample/ElephantsDream.mp4', durationText: '10:53' }
];

/** /sites/videos 接口返回体（遗迹官方导览视频） */
interface SiteVideoRaw {
  site_id: number;
  name: string;
  title: string;
  description: string;
  video_url: string;
}

export class GuideFeedStore {
  private static instance: GuideFeedStore | undefined = undefined;

  /** 信息流条目（内存模拟数据源，对应后端"信息流接口"） */
  private items: GuideFeedItem[] = [];
  /** 内置预设攻略（离线即可见；视频 URL 指向业务 CDN，联网后由播放器加载） */
  private presetItems: GuideFeedItem[] = [];
  /** 官方导览视频条目（/sites/videos 拉取，置顶展示在推荐流头部） */
  private officialItems: GuideFeedItem[] = [];
  /** 官方视频是否已成功拉取过（避免每次进 Tab 重复请求） */
  private officialLoaded: boolean = false;
  /** 新评论自增 id */
  private nextCommentId: number = 1000;

  /** 单例入口 */
  public static getInstance(): GuideFeedStore {
    if (GuideFeedStore.instance === undefined) {
      GuideFeedStore.instance = new GuideFeedStore();
    }
    return GuideFeedStore.instance;
  }

  /** 私有构造：初始化离线可见的内置预设攻略，保证无网络时攻略页仍有内容 */
  private constructor() {
    this.presetItems = this.buildPresetItems();
  }

  /** 推荐流：内置预设攻略 + 官方导览视频 + 全部攻略（浅拷贝数组，条目实例保持同一引用，保证卡片状态同步） */
  public listAll(): GuideFeedItem[] {
    return this.presetItems.concat(this.officialItems, this.items);
  }

  /** 收藏流：仅返回已收藏的攻略（含官方导览视频，与推荐流展示范围一致） */
  public listFavorited(): GuideFeedItem[] {
    return this.listAll().filter((item: GuideFeedItem): boolean => item.favorited);
  }

  /** 按 id 查找条目（含内置预设与官方条目），不存在返回 undefined */
  public getById(id: number): GuideFeedItem | undefined {
    const preset: GuideFeedItem | undefined =
      this.presetItems.find((item: GuideFeedItem): boolean => item.id === id);
    if (preset !== undefined) {
      return preset;
    }
    const official: GuideFeedItem | undefined =
      this.officialItems.find((item: GuideFeedItem): boolean => item.id === id);
    if (official !== undefined) {
      return official;
    }
    return this.items.find((item: GuideFeedItem): boolean => item.id === id);
  }

  /**
   * 拉取遗迹官方导览视频（GET /sites/videos，免鉴权），
   * 成功后置顶展示在推荐流头部并广播刷新事件；失败静默保留现有数据。
   */
  public async refreshOfficialVideos(): Promise<void> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await client.request(`${SERVER_BASE}/sites/videos`, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 8000,
        readTimeout: 8000
      });
      if (resp.responseCode !== 200) {
        hilog.warn(0x0000, TAG, 'sites/videos failed: %{public}d', resp.responseCode);
        return;
      }
      const parsed: SiteVideoRaw[] = JSON.parse(resp.result as string) as SiteVideoRaw[];
      const loaded: GuideFeedItem[] = [];
      for (const raw of parsed) {
        if (typeof raw.video_url !== 'string' || raw.video_url === '') {
          continue;
        }
        // 与内置预设攻略重复的视频跳过，避免同一视频在信息流中出现两次
        if (this.isPresetVideoUrl(raw.video_url)) {
          continue;
        }
        const options: GuideFeedItemOptions = {
          id: OFFICIAL_ID_BASE + raw.site_id,
          kind: GuideFeedKind.VIDEO,
          authorId: -1,
          authorName: OFFICIAL_AUTHOR_NAME,
          avatarColor: OFFICIAL_AUTHOR_COLOR,
          authorFollowed: false,
          publishTime: Date.now(),
          title: raw.title !== '' ? raw.title : `${raw.name} · 官方导览`,
          content: raw.description,
          images: [],
          videoUrl: raw.video_url,
          liked: false,
          likeCount: 0,
          favorited: false,
          favoriteCount: 0,
          comments: [],
          official: true
        };
        loaded.push(new GuideFeedItem(options));
      }
      if (loaded.length > 0) {
        this.officialItems = loaded;
        this.officialLoaded = true;
        this.notifyChanged();
      }
      hilog.info(0x0000, TAG, 'official videos loaded: %{public}d', loaded.length);
    } catch (error) {
      hilog.warn(0x0000, TAG, 'refreshOfficialVideos failed: %{public}s', JSON.stringify(error));
    } finally {
      client.destroy();
    }
  }

  /** 官方视频是否已拉取过（页面据此决定是否需要重新请求） */
  public isOfficialLoaded(): boolean {
    return this.officialLoaded;
  }

  /** 切换点赞状态（对应后端"点赞/取消点赞"接口） */
  public toggleLike(id: number): void {
    const item: GuideFeedItem | undefined = this.getById(id);
    if (item === undefined) {
      return;
    }
    item.liked = !item.liked;
    item.likeCount = item.likeCount + (item.liked ? 1 : -1);
  }

  /** 切换收藏状态（对应后端"收藏/取消收藏"接口），并广播收藏变更事件供收藏页签实时刷新 */
  public toggleFavorite(id: number): void {
    const item: GuideFeedItem | undefined = this.getById(id);
    if (item === undefined) {
      return;
    }
    item.favorited = !item.favorited;
    item.favoriteCount = item.favoriteCount + (item.favorited ? 1 : -1);
    emitter.emit({ eventId: EVENT_FAVORITE_CHANGED });
  }

  /** 发表评论：整体重新赋值 comments 数组（保证 V1 状态观测能够感知） */
  public addComment(id: number, content: string): void {
    const item: GuideFeedItem | undefined = this.getById(id);
    if (item === undefined) {
      return;
    }
    const comment: GuideFeedComment = {
      id: this.nextCommentId,
      authorName: CURRENT_USER_NAME,
      avatarColor: CURRENT_USER_COLOR,
      content: content,
      createTime: Date.now()
    };
    this.nextCommentId = this.nextCommentId + 1;
    item.comments = item.comments.concat([comment]);
  }

  /** 发布图文文字攻略：插入到信息流头部并广播刷新事件 */
  public publishTextGuide(title: string, content: string, images: string[]): void {
    const options: GuideFeedItemOptions = {
      id: this.nextItemId(),
      kind: GuideFeedKind.TEXT,
      official: false,
      authorId: 0,
      authorName: CURRENT_USER_NAME,
      avatarColor: CURRENT_USER_COLOR,
      authorFollowed: true,
      publishTime: Date.now(),
      title: title,
      content: content,
      images: images,
      videoUrl: '',
      liked: false,
      likeCount: 0,
      favorited: false,
      favoriteCount: 0,
      comments: []
    };
    this.items.unshift(new GuideFeedItem(options));
    this.notifyChanged();
  }

  /** 发布视频攻略：插入到信息流头部并广播刷新事件 */
  public publishVideoGuide(title: string, content: string, videoUrl: string): void {
    const options: GuideFeedItemOptions = {
      id: this.nextItemId(),
      kind: GuideFeedKind.VIDEO,
      official: false,
      authorId: 0,
      authorName: CURRENT_USER_NAME,
      avatarColor: CURRENT_USER_COLOR,
      authorFollowed: true,
      publishTime: Date.now(),
      title: title,
      content: content,
      images: [],
      videoUrl: videoUrl,
      liked: false,
      likeCount: 0,
      favorited: false,
      favoriteCount: 0,
      comments: []
    };
    this.items.unshift(new GuideFeedItem(options));
    this.notifyChanged();
  }

  /** 构建内置预设攻略（离线即可见；视频/配图在联网后由播放器/图片组件加载） */
  private buildPresetItems(): GuideFeedItem[] {
    const now: number = Date.now();
    const hourMs: number = 3600000;
    const presets: GuideFeedItem[] = [];

    const c501: GuideFeedComment = {
      id: 501,
      authorName: '大河漂流记',
      avatarColor: '#0E7490',
      content: '去年秋天去过仰韶村遗址，彩陶展非常震撼，值得专程一趟！',
      createTime: now - 2 * hourMs
    };
    const c502: GuideFeedComment = {
      id: 502,
      authorName: '伊洛之风',
      avatarColor: '#7C2D12',
      content: '已收藏，周末就出发～',
      createTime: now - 1 * hourMs
    };
    const v1: GuideFeedItemOptions = {
      id: PRESET_ID_BASE + 1,
      kind: GuideFeedKind.VIDEO,
      official: true,
      authorId: -1,
      authorName: OFFICIAL_AUTHOR_NAME,
      avatarColor: OFFICIAL_AUTHOR_COLOR,
      authorFollowed: false,
      publishTime: now - 3 * hourMs,
      title: '寻根仰韶：中国考古百年从这里出发',
      content: '1921年瑞典学者安特生在渑池县仰韶村发掘，揭开中国现代考古学序幕。本攻略带你沿黄河支流台地探访仰韶村遗址，看彩陶花瓣纹如何从豫西走向大半个中国。',
      images: [],
      videoUrl: 'https://memory-of-the-yellow-river.oss-cn-beijing.aliyuncs.com/app/site_videos/1.mp4',
      liked: false,
      likeCount: 326,
      favorited: false,
      favoriteCount: 89,
      comments: [c501, c502]
    };
    presets.push(new GuideFeedItem(v1));

    const c503: GuideFeedComment = {
      id: 503,
      authorName: '洛浦月光',
      avatarColor: '#9A3412',
      content: '绿松石龙形器不愧是"超级国宝"，二里头夏都遗址博物馆记得提前预约。',
      createTime: now - 6 * hourMs
    };
    const v2: GuideFeedItemOptions = {
      id: PRESET_ID_BASE + 2,
      kind: GuideFeedKind.VIDEO,
      official: true,
      authorId: -1,
      authorName: OFFICIAL_AUTHOR_NAME,
      avatarColor: OFFICIAL_AUTHOR_COLOR,
      authorFollowed: false,
      publishTime: now - 8 * hourMs,
      title: '最早的中国：二里头遗址探秘',
      content: '伊洛河交汇的夹河滩地上藏着"最早的中国"。二里头夏都遗址的绿松石龙形器、青铜爵与井字形大道等你亲身打卡，建议傍晚前往，遗址公园的落日与洛河格外动人。',
      images: [],
      videoUrl: 'https://memory-of-the-yellow-river.oss-cn-beijing.aliyuncs.com/app/site_videos/8.mp4',
      liked: false,
      likeCount: 458,
      favorited: false,
      favoriteCount: 132,
      comments: [c503]
    };
    presets.push(new GuideFeedItem(v2));

    const c504: GuideFeedComment = {
      id: 504,
      authorName: '香山小住',
      avatarColor: '#065F46',
      content: '夜游龙门强烈推荐，卢舍那大佛在灯光下的剪影太震撼了。',
      createTime: now - 20 * hourMs
    };
    const v3: GuideFeedItemOptions = {
      id: PRESET_ID_BASE + 3,
      kind: GuideFeedKind.VIDEO,
      official: true,
      authorId: -1,
      authorName: OFFICIAL_AUTHOR_NAME,
      avatarColor: OFFICIAL_AUTHOR_COLOR,
      authorFollowed: false,
      publishTime: now - 26 * hourMs,
      title: '龙门石窟：伊阙两岸的千年佛光',
      content: '与云冈、敦煌并称中国三大石窟。攻略内含西山-东山-香山寺-白园的经典游览动线，夜游项目记得提前查询开放时间。',
      images: [],
      videoUrl: 'https://memory-of-the-yellow-river.oss-cn-beijing.aliyuncs.com/app/site_videos/12.mp4',
      liked: false,
      likeCount: 612,
      favorited: false,
      favoriteCount: 205,
      comments: [c504]
    };
    presets.push(new GuideFeedItem(v3));

    const c505: GuideFeedComment = {
      id: 505,
      authorName: '风陵渡口',
      avatarColor: '#4338CA',
      content: '古渡口日落绝了，第三天的黄河湿地记得带长焦镜头。',
      createTime: now - 40 * hourMs
    };
    const t1: GuideFeedItemOptions = {
      id: PRESET_ID_BASE + 4,
      kind: GuideFeedKind.TEXT,
      official: true,
      authorId: -1,
      authorName: OFFICIAL_AUTHOR_NAME,
      avatarColor: OFFICIAL_AUTHOR_COLOR,
      authorFollowed: false,
      publishTime: now - 50 * hourMs,
      title: '黄河古渡口自驾三日游',
      content: 'D1 三门峡：函谷关感受"紫气东来"，傍晚到大坝看黄河安澜；D2 沿黄河北岸经风陵渡，打卡黄河、渭河、洛河三河交汇奇观，宿芮城；D3 运城：解州关帝庙、永乐宫壁画，顺路探访西侯度遗址的圣火公园。全程约480公里，路况良好，注意渡口附近早晚有雾。',
      images: ['grad:#F59E0B:#B45309', 'grad:#0EA5E9:#0369A1', 'grad:#10B981:#047857'],
      videoUrl: '',
      liked: false,
      likeCount: 273,
      favorited: false,
      favoriteCount: 96,
      comments: [c505]
    };
    presets.push(new GuideFeedItem(t1));

    const c506: GuideFeedComment = {
      id: 506,
      authorName: '应天门下',
      avatarColor: '#BE185D',
      content: '应天门灯光秀每晚两场，记得提前四十分钟占位！',
      createTime: now - 60 * hourMs
    };
    const t2: GuideFeedItemOptions = {
      id: PRESET_ID_BASE + 5,
      kind: GuideFeedKind.TEXT,
      official: true,
      authorId: -1,
      authorName: OFFICIAL_AUTHOR_NAME,
      avatarColor: OFFICIAL_AUTHOR_COLOR,
      authorFollowed: false,
      publishTime: now - 74 * hourMs,
      title: '洛阳一日游：博物馆 · 白马寺 · 隋唐洛阳城',
      content: '上午洛阳博物馆（免费，需预约，镇馆之宝东汉石辟邪别错过）；中午水席宴，推荐真不同饭店；下午白马寺，中国第一古刹，国际佛殿苑的泰式、印度式佛殿很出片；傍晚应天门北广场看灯光秀，夜登应天门俯瞰隋唐洛阳城轴线。市内地铁+打车即可，全天人均150元左右。',
      images: ['grad:#8B5CF6:#4C1D95', 'grad:#F472B6:#9D174D'],
      videoUrl: '',
      liked: false,
      likeCount: 341,
      favorited: false,
      favoriteCount: 118,
      comments: [c506]
    };
    presets.push(new GuideFeedItem(t2));

    return presets;
  }

  /** 判断视频地址是否已被内置预设攻略使用（官方导览拉取时据此去重） */
  private isPresetVideoUrl(url: string): boolean {
    return this.presetItems.some((item: GuideFeedItem): boolean => item.videoUrl === url);
  }

  /** 生成自增条目 id */
  private nextItemId(): number {
    let maxId: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id > maxId) {
        maxId = this.items[i].id;
      }
    }
    return maxId + 1;
  }

  /** 广播"信息流已变更"事件，订阅方（攻略 Tab）收到后重新拉取列表 */
  private notifyChanged(): void {
    emitter.emit({ eventId: EVENT_FEED_CHANGED });
  }
}
