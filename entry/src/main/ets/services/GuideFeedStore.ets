/**
 * 攻略信息流数据仓库（单例）。
 *
 * 当前为本地模拟数据版：数据全部写死在内存中，不对接后端、不做真实文件上传；
 * 类名与方法的语义与后端接口一一对应（listAll / listFollowed / getById /
 * toggleLike / toggleFavorite / addComment / publishTextGuide / publishVideoGuide），
 * 后续接入后端时仅需把方法内部实现替换为 HTTP 请求，上层页面无需改动。
 */
import { emitter } from '@kit.BasicServicesKit';
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SERVER_BASE } from '../common/constants/Constants';
import {
  EVENT_FEED_CHANGED,
  GuideFeedComment,
  GuideFeedItem,
  GuideFeedItemOptions,
  GuideFeedKind
} from '../model/GuideFeed';

/** 当前登录用户（模拟）：发布攻略 / 发表评论时作为操作者展示 */
const CURRENT_USER_NAME: string = '黄河旅人';
const CURRENT_USER_COLOR: string = '#B45309';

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

const TAG = 'GuideFeedStore';

/** 官方导览视频条目 id 基数（siteId 1..35 -> id 900001..900035，与用户发布内容隔离） */
const OFFICIAL_ID_BASE: number = 900000;
/** 官方内容作者展示名与头像底色 */
const OFFICIAL_AUTHOR_NAME: string = '黄河记忆官方';
const OFFICIAL_AUTHOR_COLOR: string = '#B45309';

/** 服务器 /sites/videos 接口返回体（原始 snake_case 结构） */
interface SiteVideoRaw {
  site_id?: number;
  name?: string;
  title?: string;
  description?: string;
  video_url?: string;
}

export class GuideFeedStore {
  private static instance: GuideFeedStore | undefined = undefined;

  /** 信息流条目（内存模拟数据源，对应后端"信息流接口"） */
  private items: GuideFeedItem[] = [];
  /** 新评论自增 id */
  private nextCommentId: number = 1000;
  /** 官方导览视频是否已从服务器加载过（会话内只拉一次） */
  private officialLoaded: boolean = false;

  /** 单例入口 */
  public static getInstance(): GuideFeedStore {
    if (GuideFeedStore.instance === undefined) {
      GuideFeedStore.instance = new GuideFeedStore();
    }
    return GuideFeedStore.instance;
  }

  /** 私有构造：初始化模拟数据（时间戳基于当前时间偏移，保证相对时间展示自然） */
  private constructor() {
    const now: number = Date.now();
    const minute: number = 60000;
    const hour: number = 3600000;
    const day: number = 86400000;

    // ---------- 模拟数据（黄河主题攻略） ----------
    const mockItems: GuideFeedItemOptions[] = [
      {
        id: 1,
        kind: GuideFeedKind.VIDEO,
        authorId: 2,
        authorName: '壶口飞鸿',
        avatarColor: '#BE123C',
        authorFollowed: false,
        publishTime: now - 2 * hour,
        title: '壶口瀑布汛期航拍：千里黄河一壶收',
        content: '七月汛期的壶口瀑布，水量达到全年峰值。无人机航拍视角下，浊浪翻滚、水雾冲天，"千里黄河一壶收"的震撼扑面而来。最佳观赏点在山西侧龙洞，可仰视瀑布全貌，记得带好雨衣与相机防水罩。',
        images: [],
        videoUrl: 'https://storage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
        liked: false,
        likeCount: 1204,
        favorited: false,
        favoriteCount: 356,
        comments: [
          {
            id: 11,
            authorName: '九曲旅人',
            avatarColor: '#0E7490',
            content: '这个视角太震撼了，周末就出发！',
            createTime: now - 1 * hour
          },
          {
            id: 12,
            authorName: '河套牧歌',
            avatarColor: '#166534',
            content: '请教下航拍报备流程麻烦吗？',
            createTime: now - 40 * minute
          }
        ],
        isOfficial: false,
        siteId: -1
      },
      {
        id: 2,
        kind: GuideFeedKind.TEXT,
        authorId: 1,
        authorName: '九曲旅人',
        avatarColor: '#0E7490',
        authorFollowed: true,
        publishTime: now - 5 * hour,
        title: '青海玛多 · 黄河源头两日攻略',
        content: 'Day1 从西宁出发，沿共玉高速约5小时到玛多县城，下午包车前往星星海与黄河源头两湖（扎陵湖、鄂陵湖），海拔4300+注意缓行防高反；Day2 清晨看鄂陵湖日出，上午到牛头碑打卡，午后返程。全程吃住都在玛多县城，条件一般但补给充足。',
        images: ['grad:#0EA5E9:#0369A1', 'grad:#38BDF8:#075985', 'grad:#7DD3FC:#0C4A6E'],
        videoUrl: '',
        liked: true,
        likeCount: 328,
        favorited: false,
        favoriteCount: 97,
        comments: [
          {
            id: 21,
            authorName: '黄河老醋',
            avatarColor: '#B45309',
            content: '星星海真的绝，湖水像打翻的调色盘。',
            createTime: now - 3 * hour
          },
          {
            id: 22,
            authorName: '齐鲁观澜',
            avatarColor: '#1D4ED8',
            content: '高反严重吗？带老人去合适不？',
            createTime: now - 2 * hour
          },
          {
            id: 23,
            authorName: '壶口飞鸿',
            avatarColor: '#BE123C',
            content: '已收藏，下个月走一趟。',
            createTime: now - 1 * hour
          }
        ],
        isOfficial: false,
        siteId: -1
      },
      {
        id: 3,
        kind: GuideFeedKind.VIDEO,
        authorId: 4,
        authorName: '河套牧歌',
        avatarColor: '#166534',
        authorFollowed: true,
        publishTime: now - 8 * hour,
        title: '老牛湾延时：长城与黄河在这里握手',
        content: '山西偏关老牛湾，长城与黄河第一次交汇的地方。凌晨四点半爬上观景台，记录下延时日出：黄河在脚下转出一个接近270度的大弯，晨光把对岸的黄土坡染成金色。',
        images: [],
        videoUrl: 'https://storage.googleapis.com/gtv-videos-bucket/sample/ElephantsDream.mp4',
        liked: false,
        likeCount: 866,
        favorited: true,
        favoriteCount: 412,
        comments: [
          {
            id: 31,
            authorName: '黄河旅人',
            avatarColor: CURRENT_USER_COLOR,
            content: '蹲一个机位坐标！',
            createTime: now - 6 * hour
          }
        ],
        isOfficial: false,
        siteId: -1
      },
      {
        id: 4,
        kind: GuideFeedKind.TEXT,
        authorId: 3,
        authorName: '黄河老醋',
        avatarColor: '#B45309',
        authorFollowed: true,
        publishTime: now - 26 * hour,
        title: '兰州 CityWalk 一日线：从中山桥到白塔山',
        content: '路线：中山桥 → 黄河母亲雕塑 → 水车博览园 → 白塔山公园。早上九点从中山桥开始，桥上拍黄河第一桥的晨光；沿南滨河东路向东步行2公里到黄河母亲雕塑；中午一定要吃一碗地道牛肉面（记得说"二细、辣子多"）；下午登白塔山，俯瞰黄河穿城而过的全景；傍晚回到桥边喝三炮台，看羊皮筏子从脚下漂过。全程步行约8公里，穿舒适的鞋。',
        images: ['grad:#FCD34D:#D97706', 'grad:#FDBA74:#C2410C'],
        videoUrl: '',
        liked: false,
        likeCount: 156,
        favorited: false,
        favoriteCount: 48,
        comments: [],
        isOfficial: false,
        siteId: -1
      },
      {
        id: 5,
        kind: GuideFeedKind.TEXT,
        authorId: 5,
        authorName: '齐鲁观澜',
        avatarColor: '#1D4ED8',
        authorFollowed: false,
        publishTime: now - 2 * day,
        title: '济南泉水游：趵突泉 + 黑虎泉 + 大明湖',
        content: '济南的魂在泉水。上午趵突泉（门票40，看点是三股水喷涌），出来后过马路就是五龙潭；中午在芙蓉街解决午饭，把子肉配甜沫是本地标配；下午沿护城河步行到黑虎泉，泉池边打水的老济南人是最好的风景；傍晚从超然楼进大明湖，看"四面荷花三面柳，一城山色半城湖"。提示：黑虎泉、大明湖均免费，泉水直饮点记得带空瓶。',
        images: ['grad:#6EE7B7:#047857'],
        videoUrl: '',
        liked: false,
        likeCount: 245,
        favorited: false,
        favoriteCount: 76,
        comments: [
          {
            id: 51,
            authorName: '九曲旅人',
            avatarColor: '#0E7490',
            content: '超然楼亮灯瞬间确实出片。',
            createTime: now - 1 * day
          }
        ],
        isOfficial: false,
        siteId: -1
      },
      {
        id: 6,
        kind: GuideFeedKind.VIDEO,
        authorId: 1,
        authorName: '九曲旅人',
        avatarColor: '#0E7490',
        authorFollowed: true,
        publishTime: now - 3 * day,
        title: '郑州黄河文化公园骑行 Vlog',
        content: '从市区租共享单车，沿江山路一路向北骑到黄河文化公园。五龙峰观景台远眺黄河，炎黄二帝塑像仰拍非常出片。回程顺路去了花园口，看1938年扒口处纪念碑，历史与眼前的大河重叠在一起。',
        images: [],
        videoUrl: 'https://media.w3.org/2010/05/sierra/movie.mp4',
        liked: false,
        likeCount: 512,
        favorited: false,
        favoriteCount: 133,
        comments: [],
        isOfficial: false,
        siteId: -1
      }
    ];

    for (let i = 0; i < mockItems.length; i++) {
      this.items.push(new GuideFeedItem(mockItems[i]));
    }
  }

  /** 推荐流：返回全部攻略（返回浅拷贝数组，条目实例保持同一引用，保证卡片状态同步） */
  public listAll(): GuideFeedItem[] {
    return this.items.slice();
  }

  /** 关注流：仅返回已关注作者的攻略 */
  public listFollowed(): GuideFeedItem[] {
    return this.items.filter((item: GuideFeedItem): boolean => item.authorFollowed);
  }

  /** 按 id 查找条目，不存在返回 undefined */
  public getById(id: number): GuideFeedItem | undefined {
    return this.items.find((item: GuideFeedItem): boolean => item.id === id);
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

  /** 切换收藏状态（对应后端"收藏/取消收藏"接口） */
  public toggleFavorite(id: number): void {
    const item: GuideFeedItem | undefined = this.getById(id);
    if (item === undefined) {
      return;
    }
    item.favorited = !item.favorited;
    item.favoriteCount = item.favoriteCount + (item.favorited ? 1 : -1);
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
      comments: [],
      isOfficial: false,
      siteId: -1
    };
    this.items.unshift(new GuideFeedItem(options));
    this.notifyChanged();
  }

  /** 发布视频攻略：插入到信息流头部并广播刷新事件 */
  public publishVideoGuide(title: string, content: string, videoUrl: string): void {
    const options: GuideFeedItemOptions = {
      id: this.nextItemId(),
      kind: GuideFeedKind.VIDEO,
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
      comments: [],
      isOfficial: false,
      siteId: -1
    };
    this.items.unshift(new GuideFeedItem(options));
    this.notifyChanged();
  }

  /**
   * 从业务服务器拉取遗迹官方导览视频，转换为官方条目置顶插入信息流。
   *
   * 服务器不可达 / 接口未就绪时静默跳过（保持现有本地模拟流不变）；
   * 加载成功后广播 EVENT_FEED_CHANGED，攻略 Tab 收到后重新拉取列表。
   * videoUrl 兼容两种形态：OSS 完整 https 地址直接使用；
   * 相对路径（assets/site_videos/x.mp4）按 SERVER_BASE 拼接。
   */
  public async loadOfficialVideos(): Promise<void> {
    if (this.officialLoaded) {
      return;
    }
    const client: http.HttpRequest = http.createHttp();
    try {
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 5000,
        readTimeout: 8000
      };
      const resp: http.HttpResponse = await client.request(SERVER_BASE + '/sites/videos', options);
      if (resp.responseCode !== 200) {
        hilog.warn(0x0000, TAG, 'official videos unavailable, code: %{public}d', resp.responseCode);
        return;
      }
      const parsed: SiteVideoRaw[] = JSON.parse(resp.result as string) as SiteVideoRaw[];
      const officialItems: GuideFeedItem[] = [];
      for (let i = 0; i < parsed.length; i++) {
        const raw: SiteVideoRaw = parsed[i];
        if (typeof raw.site_id !== 'number' || typeof raw.video_url !== 'string' ||
          raw.video_url === '') {
          continue;
        }
        const videoUrl: string = raw.video_url.startsWith('http')
          ? raw.video_url
          : SERVER_BASE + '/' + raw.video_url.replace(/^\//, '');
        const itemOptions: GuideFeedItemOptions = {
          id: OFFICIAL_ID_BASE + raw.site_id,
          kind: GuideFeedKind.VIDEO,
          authorId: -1,
          authorName: OFFICIAL_AUTHOR_NAME,
          avatarColor: OFFICIAL_AUTHOR_COLOR,
          authorFollowed: false,
          publishTime: Date.now(),
          title: typeof raw.title === 'string' && raw.title !== '' ? raw.title : '官方导览',
          content: typeof raw.description === 'string' ? raw.description : '',
          images: [],
          videoUrl: videoUrl,
          liked: false,
          likeCount: 0,
          favorited: false,
          favoriteCount: 0,
          comments: [],
          isOfficial: true,
          siteId: raw.site_id
        };
        officialItems.push(new GuideFeedItem(itemOptions));
      }
      if (officialItems.length === 0) {
        return;
      }
      // 移除上一轮官方条目（若有），把最新官方视频整体置顶
      this.items = this.items.filter((item: GuideFeedItem): boolean => item.id < OFFICIAL_ID_BASE);
      this.items = officialItems.concat(this.items);
      this.officialLoaded = true;
      this.notifyChanged();
      hilog.info(0x0000, TAG, 'official videos loaded: %{public}d', officialItems.length);
    } catch (error) {
      hilog.warn(0x0000, TAG, 'loadOfficialVideos failed: %{public}s', JSON.stringify(error));
    } finally {
      client.destroy();
    }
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
