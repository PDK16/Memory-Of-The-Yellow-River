import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GuideFeedItem, GuideFeedKind } from '../model/GuideFeed';
import { GuideFeedStore } from '../services/GuideFeedStore';
import { formatRelativeTime } from '../common/utils/TimeUtil';
import {
  COLOR_DANGER,
  COLOR_FAVORITE,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY
} from '../common/constants/Constants';
import { FeedVideoPlayer } from './FeedVideoPlayer';

const TAG = 'GuideFeedCard';
const LONG_TEXT_LENGTH: number = 100;
const COLLAPSED_MAX_LINES: number = 6;

@Component
export struct GuideFeedCard {
  @ObjectLink item: GuideFeedItem;
  @Prop isActive: boolean = false;
  @State expanded: boolean = false;

  private store: GuideFeedStore = GuideFeedStore.getInstance();

  private isLongText(): boolean {
    return this.item.content.length > LONG_TEXT_LENGTH;
  }

  private goDetail(): void {
    const params: Record<string, Object> = { 'feedId': this.item.id };
    router.pushUrl({ url: 'pages/GuideFeedDetailPage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'pushUrl GuideFeedDetailPage failed: %{public}s', JSON.stringify(error));
      });
  }

  private onLike(): void {
    this.store.toggleLike(this.item.id);
  }

  private onFavorite(): void {
    this.store.toggleFavorite(this.item.id);
  }

  private isRealImage(url: string): boolean {
    return url.startsWith('http');
  }

  private gradColors(url: string): Array<[ResourceColor, number]> {
    const parts: string[] = url.split(':');
    if (parts.length < 3) {
      return [['#E5E7EB', 0.0], ['#9CA3AF', 1.0]];
    }
    return [[parts[1], 0.0], [parts[2], 1.0]];
  }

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

  @Builder
  cardHeader() {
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
        Row({ space: 5 }) {
          Text(this.item.authorName)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.item.official) {
            Text('官方')
              .fontSize(9)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_DANGER)
              .borderRadius(3)
              .padding({ left: 4, right: 4, top: 1, bottom: 1 })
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
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  actionBar() {
    Row({ space: 22 }) {
      Blank()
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
      this.goDetail();
    })
  }
}
