/**
 * 攻略信息流数据仓库（单例）。
 *
 * 信息流来源：遗迹官方导览视频（服务端 /sites/videos 拉取）+ 用户本地发布内容；不内置模拟数据。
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

  /** 私有构造：信息流不内置模拟数据，仅展示官方导览视频（/sites/videos 拉取）与用户发布内容 */
  private constructor() {
  }

  /** 推荐流：官方导览视频置顶 + 全部攻略（浅拷贝数组，条目实例保持同一引用，保证卡片状态同步） */
  public listAll(): GuideFeedItem[] {
    return this.officialItems.concat(this.items);
  }

  /** 收藏流：仅返回已收藏的攻略（含官方导览视频，与推荐流展示范围一致） */
  public listFavorited(): GuideFeedItem[] {
    return this.listAll().filter((item: GuideFeedItem): boolean => item.favorited);
  }

  /** 按 id 查找条目（含官方条目），不存在返回 undefined */
  public getById(id: number): GuideFeedItem | undefined {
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
