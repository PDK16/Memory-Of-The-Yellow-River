
export enum GuideFeedKind {
  TEXT = 0,
  VIDEO = 1
}

export interface GuideFeedComment {
  id: number;
  authorName: string;
  avatarColor: string;
  content: string;
  createTime: number;
}

@Observed
export class GuideFeedItem {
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
  official: boolean;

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
    this.official = options.official;
  }
}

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
  official: boolean;
}

export const EVENT_FEED_CHANGED: number = 9528;

export const EVENT_FAVORITE_CHANGED: number = 9529;
