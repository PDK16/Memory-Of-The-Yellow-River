/**
 * 攻略信息流卡片组件（小红书笔记风格单列卡片，独立封装，便于后续对接后端）。
 *
 * 结构：
 * 1. 头部：发布者头像（首字色块）、昵称、发布时间；
 * 2. 内容区（按类型）：
 *    - 图文攻略：标题 + 正文（超长自动折叠，可 展开/收起）+ 配图（1图大图 / 多图三列网格）；
 *    - 视频攻略：卡片内嵌视频播放器（静音自动播放、可暂停）+ 标题 + 文字描述；
 * 3. 右下角操作区：点赞（可切换状态）/ 评论（跳转详情评论区）/ 收藏（可切换状态）。
 *
 * 数据通过 @ObjectLink 直接感知 GuideFeedItem 字段变化（点赞/收藏/评论后自动刷新），
 * 对接后端时仅需保证接口返回体能映射为 GuideFeedItem，本组件无需改动。
 */
import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GuideFeedItem, GuideFeedKind } from '../model/GuideFeed';
import { GuideFeedStore } from '../services/GuideFeedStore';
import { RouteUtil } from '../common/utils/RouteUtil';
import { formatRelativeTime } from '../common/utils/TimeUtil';
import {
  COLOR_DANGER,
  COLOR_FAVORITE,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY
} from '../common/constants/Constants';
import { FeedVideoPlayer } from './FeedVideoPlayer';

const TAG = 'GuideFeedCard';
/** 超过该字数判定为长文，显示"展开全文/收起" */
const LONG_TEXT_LENGTH: number = 100;
/** 折叠时正文最多显示行数 */
const COLLAPSED_MAX_LINES: number = 6;

@Component
export struct GuideFeedCard {
  /** 攻略条目数据（@ObjectLink：store 中同一实例被修改时卡片自动刷新） */
  @ObjectLink item: GuideFeedItem;
  /** 是否为信息流当前吸附（激活）项：视频攻略仅在该状态自动播放 */
  @Prop isActive: boolean = false;
  /** 长文是否处于展开状态 */
  @State expanded: boolean = false;

  private store: GuideFeedStore = GuideFeedStore.getInstance();

  /** 是否长文（需要折叠） */
  private isLongText(): boolean {
    return this.item.content.length > LONG_TEXT_LENGTH;
  }

  /** 跳转攻略详情页（携带条目 id） */
  private goDetail(): void {
    const params: Record<string, Object> = { 'feedId': this.item.id };
    router.pushUrl({ url: 'pages/GuideFeedDetailPage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'pushUrl GuideFeedDetailPage failed: %{public}s', JSON.stringify(error));
      });
  }

  /** 点赞 / 取消点赞（切换状态） */
  private onLike(): void {
    this.store.toggleLike(this.item.id);
  }

  /** 收藏 / 取消收藏（切换状态） */
  private onFavorite(): void {
    this.store.toggleFavorite(this.item.id);
  }

  /** 配图是否为真实图片 URL（模拟数据使用 'grad:起始色:结束色' 渐变占位标记） */
  private isRealImage(url: string): boolean {
    return url.startsWith('http');
  }

  /** 解析渐变占位标记的颜色对 */
  private gradColors(url: string): Array<[ResourceColor, number]> {
    const parts: string[] = url.split(':');
    if (parts.length < 3) {
      return [['#E5E7EB', 0.0], ['#9CA3AF', 1.0]];
    }
    return [[parts[1], 0.0], [parts[2], 1.0]];
  }

  /** 单张配图渲染：真实 URL 走图片加载，模拟标记渲染渐变占位块 */
  @Builder
  imageCell(url: string, index: number, cellHeight: number) {
    if (this.isRealImage(url)) {
      Image(url)
        .width('100%')
        .height(cellHeight)
        .borderRadius(10)
        .objectFit(ImageFit.Cover)
        .alt($r('app.media.startIcon'))
    } else {
      Column({ space: 4 }) {
        Text(`图 ${index + 1}`)
          .fontSize(12)
          .fontColor('#FFFFFF')
          .opacity(0.85)
        Text('模拟配图')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .opacity(0.6)
      }
      .width('100%')
      .height(cellHeight)
      .borderRadius(10)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .linearGradient({ angle: 135, colors: this.gradColors(url) })
    }
  }

  /** 配图网格：1 图大图展示；多图三列网格布局 */
  @Builder
  imageGrid() {
    if (this.item.images.length === 1) {
      this.imageCell(this.item.images[0], 0, 180)
    } else if (this.item.images.length > 1) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.item.images, (url: string, index: number) => {
          Column() {
            this.imageCell(url, index, 110)
          }
          .width('32.5%')
          .margin({ right: index % 3 === 2 ? 0 : 3, bottom: 6 })
        }, (url: string, index: number) => `${this.item.id}-img-${index}`)
      }
      .width('100%')
    }
  }

  /** 头部：发布者头像 + 昵称 + 发布时间 */
  @Builder
  cardHeader() {
    Row({ space: 10 }) {
      // 头像：昵称首字圆形色块（模拟头像；后端接入后可替换为头像图片 URL）
      Text(this.item.authorName.length > 0 ? this.item.authorName.substring(0, 1) : '友')
        .width(40)
        .height(40)
        .borderRadius(20)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .backgroundColor(this.item.avatarColor)
      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text(this.item.authorName)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          // 官方内容徽标（遗迹官方导览视频）
          if (this.item.isOfficial) {
            Text('官方')
              .fontSize(9)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .borderRadius(4)
              .backgroundColor(COLOR_DANGER)
          }
        }
        .alignItems(VerticalAlign.Center)
        Text(formatRelativeTime(this.item.publishTime))
          .fontSize(11)
          .fontColor(COLOR_TEXT_TERTIARY)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  /** 图文攻略内容区：标题 + 可折叠正文 + 配图 */
  @Builder
  textBody() {
    Column({ space: 8 }) {
      if (this.item.title !== '') {
        Text(this.item.title)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .width('100%')
      }
      Text(this.item.content)
        .fontSize(14)
        .fontColor(COLOR_TEXT_SECONDARY)
        .lineHeight(22)
        .width('100%')
        .maxLines(this.expanded ? 10000 : COLLAPSED_MAX_LINES)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      // 长文折叠/展开开关
      if (this.isLongText()) {
        Text(this.expanded ? '收起' : '展开全文')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_DANGER)
          .onClick(() => {
            this.expanded = !this.expanded;
          })
      }
      this.imageGrid()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 视频攻略内容区：内嵌播放器 + 标题 + 文字描述 */
  @Builder
  videoBody() {
    Column({ space: 8 }) {
      FeedVideoPlayer({
        videoUrl: this.item.videoUrl,
        isActive: this.isActive
      })
      if (this.item.title !== '') {
        Text(this.item.title)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .width('100%')
      }
      Text(this.item.content)
        .fontSize(13)
        .fontColor(COLOR_TEXT_SECONDARY)
        .lineHeight(20)
        .width('100%')
        .maxLines(4)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      // 官方导览视频：提供对应遗迹详情页入口
      if (this.item.isOfficial && this.item.siteId > 0) {
        Row({ space: 4 }) {
          Text(`查看「${this.item.title.replace(' · 官方导览', '')}」遗迹详情`)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_DANGER)
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(12)
            .fontColor([COLOR_DANGER])
        }
        .alignItems(VerticalAlign.Center)
        .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        .borderRadius(999)
        .backgroundColor('#FEF2F2')
        .onClick(() => {
          RouteUtil.goSiteDetail(this.item.siteId);
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  /** 右下角操作区：点赞 / 评论 / 收藏 */
  @Builder
  actionBar() {
    Row({ space: 22 }) {
      Blank()
      // 点赞（点击切换状态）
      Column({ space: 2 }) {
        SymbolGlyph(this.item.liked ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
          .fontSize(22)
          .fontColor([this.item.liked ? COLOR_DANGER : COLOR_TEXT_TERTIARY])
        Text(this.item.likeCount.toString())
          .fontSize(10)
          .fontColor(this.item.liked ? COLOR_DANGER : COLOR_TEXT_TERTIARY)
      }
      .alignItems(HorizontalAlign.Center)
      .onClick(() => {
        this.onLike();
      })
      // 评论（跳转详情页评论区）
      Column({ space: 2 }) {
        SymbolGlyph($r('sys.symbol.message'))
          .fontSize(22)
          .fontColor([COLOR_TEXT_TERTIARY])
        Text(this.item.comments.length.toString())
          .fontSize(10)
          .fontColor(COLOR_TEXT_TERTIARY)
      }
      .alignItems(HorizontalAlign.Center)
      .onClick(() => {
        this.goDetail();
      })
      // 收藏（点击切换状态）
      Column({ space: 2 }) {
        SymbolGlyph(this.item.favorited ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
          .fontSize(22)
          .fontColor([this.item.favorited ? COLOR_FAVORITE : COLOR_TEXT_TERTIARY])
        Text(this.item.favoriteCount.toString())
          .fontSize(10)
          .fontColor(this.item.favorited ? COLOR_FAVORITE : COLOR_TEXT_TERTIARY)
      }
      .alignItems(HorizontalAlign.Center)
      .onClick(() => {
        this.onFavorite();
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  build() {
    Column({ space: 10 }) {
      this.cardHeader()
      if (this.item.kind === GuideFeedKind.VIDEO) {
        this.videoBody()
      } else {
        this.textBody()
      }
      this.actionBar()
    }
    .width('100%')
    .padding(16)
    .borderRadius(16)
    .backgroundColor('#FFFFFF')
    .alignItems(HorizontalAlign.Start)
    .onClick(() => {
      // 点击卡片整体进入详情页
      this.goDetail();
    })
  }
}
