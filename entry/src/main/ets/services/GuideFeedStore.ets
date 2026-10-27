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

const CURRENT_USER_NAME: string = '黄河旅人';
const CURRENT_USER_COLOR: string = '#B45309';

const OFFICIAL_AUTHOR_NAME: string = '豫河文脉 · 官方';
const OFFICIAL_AUTHOR_COLOR: string = '#B91C1C';
const OFFICIAL_ID_BASE: number = 100000;
const PRESET_ID_BASE: number = 200000;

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

interface SiteVideoRaw {
  site_id: number;
  name: string;
  title: string;
  description: string;
  video_url: string;
}

export class GuideFeedStore {
  private static instance: GuideFeedStore | undefined = undefined;

  private items: GuideFeedItem[] = [];
  private presetItems: GuideFeedItem[] = [];
  private officialItems: GuideFeedItem[] = [];
  private officialLoaded: boolean = false;
  private nextCommentId: number = 1000;

  public static getInstance(): GuideFeedStore {
    if (GuideFeedStore.instance === undefined) {
      GuideFeedStore.instance = new GuideFeedStore();
    }
    return GuideFeedStore.instance;
  }

  private constructor() {
    this.presetItems = this.buildPresetItems();
  }

  public listAll(): GuideFeedItem[] {
    return this.presetItems.concat(this.officialItems, this.items);
  }

  public listFavorited(): GuideFeedItem[] {
    return this.listAll().filter((item: GuideFeedItem): boolean => item.favorited);
  }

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

  public isOfficialLoaded(): boolean {
    return this.officialLoaded;
  }

  public toggleLike(id: number): void {
    const item: GuideFeedItem | undefined = this.getById(id);
    if (item === undefined) {
      return;
    }
    item.liked = !item.liked;
    item.likeCount = item.likeCount + (item.liked ? 1 : -1);
  }

  public toggleFavorite(id: number): void {
    const item: GuideFeedItem | undefined = this.getById(id);
    if (item === undefined) {
      return;
    }
    item.favorited = !item.favorited;
    item.favoriteCount = item.favoriteCount + (item.favorited ? 1 : -1);
    emitter.emit({ eventId: EVENT_FAVORITE_CHANGED });
  }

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

    return presets;
  }

  private isPresetVideoUrl(url: string): boolean {
    return this.presetItems.some((item: GuideFeedItem): boolean => item.videoUrl === url);
  }

  private nextItemId(): number {
    let maxId: number = 0;
    for (let i = 0; i < this.items.length; i++) {
      if (this.items[i].id > maxId) {
        maxId = this.items[i].id;
      }
    }
    return maxId + 1;
  }

  private notifyChanged(): void {
    emitter.emit({ eventId: EVENT_FEED_CHANGED });
  }
}
