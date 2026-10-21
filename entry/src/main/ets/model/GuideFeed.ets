/**
 * 攻略信息流（小红书笔记卡片 + 抖音上下滑混合流）数据模型。
 *
 * 当前阶段使用本地模拟假数据（见 services/GuideFeedStore.ets），
 * 字段设计已按"后端接口返回体"建模，后续对接后端时只需替换数据来源，
 * 页面与卡片组件无需改动。
 */

/** 攻略内容类型：TEXT = 图文文字攻略；VIDEO = 视频攻略 */
export enum GuideFeedKind {
  TEXT = 0,
  VIDEO = 1
}

/** 信息流评论（后端评论实体对应结构） */
export interface GuideFeedComment {
  id: number;
  /** 评论者昵称 */
  authorName: string;
  /** 评论者头像底色（模拟头像为"首字圆形色块"，接入后端后可替换为头像 URL 字段） */
  avatarColor: string;
  /** 评论内容 */
  content: string;
  /** 评论时间（毫秒时间戳） */
  createTime: number;
}

/**
 * 攻略信息流条目。
 * 使用 @Observed 装饰：liked / likeCount / comments 等字段被赋值修改时，
 * 持有该实例的 @ObjectLink 卡片组件与 @State 详情页均可直接感知刷新，
 * 从而实现"列表卡片"与"详情页"之间的点赞、收藏、评论数双向同步。
 */
@Observed
export class GuideFeedItem {
  /** 攻略 id（后端主键） */
  id: number;
  /** 内容类型：图文 / 视频 */
  kind: GuideFeedKind;
  /** 作者 id */
  authorId: number;
  /** 作者昵称 */
  authorName: string;
  /** 作者头像底色（模拟头像） */
  avatarColor: string;
  /** 作者是否被当前用户关注（"关注"Tab 过滤依据） */
  authorFollowed: boolean;
  /** 发布时间（毫秒时间戳） */
  publishTime: number;
  /** 标题（视频攻略为必填，图文攻略可为空） */
  title: string;
  /** 正文内容（图文攻略正文 / 视频攻略的文字描述） */
  content: string;
  /**
   * 配图列表。后端接入后为真实图片 URL（http 开头）；
   * 模拟数据使用 'grad:起始色:结束色' 占位标记，卡片按渐变色块渲染。
   */
  images: string[];
  /** 视频源 URL（仅 kind === VIDEO 时有效） */
  videoUrl: string;
  /** 当前用户是否已点赞 */
  liked: boolean;
  /** 点赞数 */
  likeCount: number;
  /** 当前用户是否已收藏 */
  favorited: boolean;
  /** 收藏数 */
  favoriteCount: number;
  /** 评论列表（评论数 = comments.length） */
  comments: GuideFeedComment[];
  /** 是否为官方内容（遗迹官方导览视频，作者名旁展示"官方"徽标） */
  isOfficial: boolean;
  /** 关联遗迹 id（官方导览视频对应 sites 表 id；普通攻略为 -1） */
  siteId: number;

  constructor(options: GuideFeedItemOptions) {
    this.id = options.id;
    this.kind = options.kind;
    this.authorId = options.authorId;
    this.authorName = options.authorName;
    this.avatarColor = options.avatarColor;
    this.authorFollowed = options.authorFollowed;
    this.publishTime = options.publishTime;
    this.title = options.title;
    this.content = options.content;
    this.images = options.images;
    this.videoUrl = options.videoUrl;
    this.liked = options.liked;
    this.likeCount = options.likeCount;
    this.favorited = options.favorited;
    this.favoriteCount = options.favoriteCount;
    this.comments = options.comments;
    this.isOfficial = options.isOfficial;
    this.siteId = options.siteId;
  }
}

/** GuideFeedItem 构造参数（与后端返回体字段对齐） */
export interface GuideFeedItemOptions {
  id: number;
  kind: GuideFeedKind;
  authorId: number;
  authorName: string;
  avatarColor: string;
  authorFollowed: boolean;
  publishTime: number;
  title: string;
  content: string;
  images: string[];
  videoUrl: string;
  liked: boolean;
  likeCount: number;
  favorited: boolean;
  favoriteCount: number;
  comments: GuideFeedComment[];
  isOfficial: boolean;
  siteId: number;
}

/** 信息流数据变更事件 ID（发布页发布成功后广播，攻略 Tab 订阅后刷新列表） */
export const EVENT_FEED_CHANGED: number = 9528;
