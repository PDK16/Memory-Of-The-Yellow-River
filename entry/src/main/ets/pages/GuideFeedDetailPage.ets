/**
 * 攻略详情页（信息流详情）：
 * 1. 完整展示攻略内容（视频攻略内嵌播放 / 图文攻略全文 + 配图）；
 * 2. 展示全部评论区，底部输入框可发表评论；
 * 3. 支持 点赞 / 收藏（与信息流卡片状态实时同步，共享同一 GuideFeedItem 实例）。
 *
 * 说明：@Entry 页面内 @State 无法感知外部（store）对同一实例的修改，
 * 按 V1 状态管理规范将详情内容抽取为 @ObjectLink 子组件
 * （GuideFeedDetailContent），点赞 / 收藏 / 评论后由 @Observed + @ObjectLink
 * 机制驱动子组件实时刷新。
 */
import { router } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GuideFeedComment, GuideFeedItem, GuideFeedKind } from '../model/GuideFeed';
import { GuideFeedStore } from '../services/GuideFeedStore';
import { formatRelativeTime } from '../common/utils/TimeUtil';
import {
  COLOR_DANGER,
  COLOR_FAVORITE,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';
import { FeedVideoPlayer } from '../components/FeedVideoPlayer';

const TAG = 'GuideFeedDetailPage';

/**
 * 评论列表子组件：
 * V1 中 ForEach 直接以 @Observed 对象的嵌套属性（item.comments）作数据源时，
 * 属性整体重新赋值不会触发 ForEach 重新 diff（表现为计数刷新、列表不新增）。
 * 此处改为 @Prop 接收评论数组：父组件因 @ObjectLink 刷新时重新求值传参，
 * @Prop 单向同步更新后驱动 ForEach 正常 diff 渲染新评论。
 */
@Component
struct CommentList {
  @Prop comments: GuideFeedComment[] = [];

  /** 单条评论 */
  @Builder
  commentRow(comment: GuideFeedComment) {
    Row({ space: 10 }) {
      // 评论者头像（首字色块）
      Text(comment.authorName.length > 0 ? comment.authorName.substring(0, 1) : '友')
        .width(32)
        .height(32)
        .borderRadius(16)
        .fontSize(13)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .backgroundColor(comment.avatarColor)
      Column({ space: 3 }) {
        Row({ space: 8 }) {
          Text(comment.authorName)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
          Text(formatRelativeTime(comment.createTime))
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        .alignItems(VerticalAlign.Center)
        Text(comment.content)
          .fontSize(13)
          .fontColor(COLOR_TEXT_SECONDARY)
          .lineHeight(19)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  build() {
    if (this.comments.length === 0) {
      Text('还没有评论，抢个沙发吧')
        .fontSize(12)
        .fontColor(COLOR_TEXT_TERTIARY)
        .width('100%')
        .padding({ top: 4, bottom: 8 })
    } else {
      Column({ space: 12 }) {
        ForEach(this.comments, (comment: GuideFeedComment) => {
          this.commentRow(comment)
        }, (comment: GuideFeedComment) => comment.id.toString())
      }
      .width('100%')
    }
  }
}

/**
 * 详情内容子组件：通过 @ObjectLink 感知 GuideFeedItem 的字段变化，
 * 点赞 / 收藏 / 发表评论后实时刷新（@Entry 页面中 @State 无此能力，故抽出）。
 */
@Component
struct GuideFeedDetailContent {
  @ObjectLink item: GuideFeedItem;
  private store: GuideFeedStore = GuideFeedStore.getInstance();

  /** 解析配图渐变占位标记的颜色对（与 GuideFeedCard 保持一致） */
  private gradColors(url: string): Array<[ResourceColor, number]> {
    const parts: string[] = url.split(':');
    if (parts.length < 3) {
      return [['#E5E7EB', 0.0], ['#9CA3AF', 1.0]];
    }
    return [[parts[1], 0.0], [parts[2], 1.0]];
  }

  /** 配图渲染：真实 URL 加载图片，模拟标记渲染渐变占位块 */
  @Builder
  detailImage(url: string, index: number, cellHeight: number) {
    if (url.startsWith('http')) {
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

  /** 详情配图区：1 图大图；多图两列网格 */
  @Builder
  detailImages() {
    if (this.item.images.length === 1) {
      this.detailImage(this.item.images[0], 0, 220)
    } else if (this.item.images.length > 1) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.item.images, (url: string, index: number) => {
          Column() {
            this.detailImage(url, index, 160)
          }
          .width('49%')
          .margin({ right: index % 2 === 1 ? 0 : 2, bottom: 6 })
        }, (url: string, index: number) => `${this.item.id}-detail-img-${index}`)
      }
      .width('100%')
    }
  }

  build() {
    Column({ space: 12 }) {
      // 作者信息
      Row({ space: 10 }) {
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
          Text(this.item.authorName)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
          Text(formatRelativeTime(this.item.publishTime))
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 视频攻略：内嵌播放（详情页恒为激活态，进入即静音自动播放）
      if (this.item.kind === GuideFeedKind.VIDEO) {
        FeedVideoPlayer({
          videoUrl: this.item.videoUrl,
          isActive: true
        })
      }

      // 标题与正文（全文展示，不折叠）
      if (this.item.title !== '') {
        Text(this.item.title)
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .width('100%')
      }
      Text(this.item.content)
        .fontSize(14)
        .fontColor(COLOR_TEXT_SECONDARY)
        .lineHeight(23)
        .width('100%')

      // 图文攻略的配图
      if (this.item.kind === GuideFeedKind.TEXT) {
        this.detailImages()
      }

      // 操作区：点赞 / 收藏（点击切换，@ObjectLink 驱动实时刷新）
      Row({ space: 26 }) {
        SymbolGlyph(this.item.liked ? $r('sys.symbol.heart_fill') : $r('sys.symbol.heart'))
          .fontSize(24)
          .fontColor([this.item.liked ? COLOR_DANGER : COLOR_TEXT_TERTIARY])
          .onClick(() => {
            this.store.toggleLike(this.item.id);
          })
        Text(this.item.likeCount.toString())
          .fontSize(12)
          .fontColor(COLOR_TEXT_TERTIARY)
          .margin({ left: -22 })
        SymbolGlyph(this.item.favorited ? $r('sys.symbol.star_fill') : $r('sys.symbol.star'))
          .fontSize(24)
          .fontColor([this.item.favorited ? COLOR_FAVORITE : COLOR_TEXT_TERTIARY])
          .onClick(() => {
            this.store.toggleFavorite(this.item.id);
          })
        Text(this.item.favoriteCount.toString())
          .fontSize(12)
          .fontColor(COLOR_TEXT_TERTIARY)
          .margin({ left: -22 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .margin({ top: 4 })

      Divider()
        .color('#E5E7EB')
        .margin({ top: 4 })

      // 评论区：全部评论（列表抽为 @Prop 子组件，保证新评论渲染）
      Text(`全部评论 (${this.item.comments.length})`)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor('#111827')
        .width('100%')
      CommentList({ comments: this.item.comments })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}

@Entry
@Component
struct GuideFeedDetailPage {
  /** 攻略详情数据（与信息流卡片共享同一实例） */
  @State item: GuideFeedItem | undefined = undefined;
  /** 评论输入框内容 */
  @State commentInput: string = '';

  private feedId: number = -1;
  private store: GuideFeedStore = GuideFeedStore.getInstance();

  aboutToAppear(): void {
    // 解析路由参数：feedId（信息流条目 id）
    const params: Object | undefined = router.getParams();
    if (params !== undefined && params !== null) {
      const record: Record<string, Object> = params as Record<string, Object>;
      const rawId: Object | undefined = record['feedId'];
      if (typeof rawId === 'number') {
        this.feedId = rawId;
      }
    }
    this.item = this.store.getById(this.feedId);
    if (this.item === undefined) {
      hilog.warn(0x0000, TAG, 'guide feed item not found, feedId: %{public}d', this.feedId);
    }
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  /** 发表评论：写入 store 后由 @ObjectLink 子组件自动刷新评论区 */
  private sendComment(): void {
    const content: string = this.commentInput.trim();
    if (content === '') {
      this.toast('评论内容不能为空');
      return;
    }
    this.store.addComment(this.feedId, content);
    this.commentInput = '';
    this.toast('评论成功');
  }

  build() {
    Column() {
      // 顶部标题栏
      Row() {
        Text('返回')
          .fontSize(14)
          .fontColor(COLOR_TEXT_SECONDARY)
          .padding({ top: 6, bottom: 6 })
          .onClick(() => {
            router.back();
          })
        Text('攻略详情')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')

      if (this.item === undefined) {
        Column({ space: 8 }) {
          Text('攻略不存在或已被删除')
            .fontSize(15)
            .fontColor(COLOR_TEXT_SECONDARY)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        // 正文（可滚动）——内容抽为 @ObjectLink 子组件，实时响应点赞/收藏/评论
        Scroll() {
          Column() {
            GuideFeedDetailContent({ item: this.item })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ top: 12, bottom: 16 })
        }
        .align(Alignment.Top)
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)

        // 底部评论输入栏
        Row({ space: 10 }) {
          TextInput({ placeholder: '说点什么…', text: this.commentInput })
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(20)
            .onChange((value: string) => {
              this.commentInput = value;
            })
          Text('发送')
            .fontSize(14)
            .fontColor('#FFFFFF')
            .padding({ left: 16, right: 16, top: 9, bottom: 9 })
            .borderRadius(999)
            .backgroundColor('#111827')
            .onClick(() => {
              this.sendComment();
            })
        }
        .width('100%')
        .padding({ top: 10, bottom: 6 })
      }
    }
    .padding({ left: 16, right: 16, top: 14, bottom: 16 })
    .width('100%')
    .height('100%')
    .backgroundColor(COLOR_UNSELECTED)
  }
}
