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

@Component
struct CommentList {
  @Prop comments: GuideFeedComment[] = [];

  @Builder
  commentRow(comment: GuideFeedComment) {
    Row({ space: 10 }) {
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

@Component
struct GuideFeedDetailContent {
  @ObjectLink item: GuideFeedItem;
  private store: GuideFeedStore = GuideFeedStore.getInstance();

  private gradColors(url: string): Array<[ResourceColor, number]> {
    const parts: string[] = url.split(':');
    if (parts.length < 3) {
      return [['#E5E7EB', 0.0], ['#9CA3AF', 1.0]];
    }
    return [[parts[1], 0.0], [parts[2], 1.0]];
  }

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

      if (this.item.kind === GuideFeedKind.VIDEO) {
        FeedVideoPlayer({
          videoUrl: this.item.videoUrl,
          isActive: true
        })
      }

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

      if (this.item.kind === GuideFeedKind.TEXT) {
        this.detailImages()
      }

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
  @State item: GuideFeedItem | undefined = undefined;
  @State commentInput: string = '';

  private feedId: number = -1;
  private store: GuideFeedStore = GuideFeedStore.getInstance();

  aboutToAppear(): void {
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
