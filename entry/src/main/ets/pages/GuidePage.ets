import { router } from '@kit.ArkUI';
import { BusinessError, emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { EVENT_FAVORITE_CHANGED, EVENT_FEED_CHANGED, GuideFeedItem } from '../model/GuideFeed';
import { GuideFeedStore } from '../services/GuideFeedStore';
import { GuideFeedCard } from '../components/GuideFeedCard';
import {
  COLOR_DANGER,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'GuidePage';
const TAB_RECOMMEND: number = 0;
const TAB_FAVORITE: number = 1;

@Component
export struct GuidePage {
  @State currentTab: number = TAB_RECOMMEND;
  @State feeds: GuideFeedItem[] = [];
  @State activeIndex: number = 0;

  private store: GuideFeedStore = GuideFeedStore.getInstance();
  private onFeedChanged = (data: emitter.EventData): void => {
    this.reloadFeeds();
  };
  private onFavoriteChanged = (data: emitter.EventData): void => {
    if (this.currentTab === TAB_FAVORITE) {
      this.reloadFeeds();
    }
  };

  aboutToAppear(): void {
    this.reloadFeeds();
    if (!this.store.isOfficialLoaded()) {
      this.store.refreshOfficialVideos();
    }
    const feedEvent: emitter.InnerEvent = { eventId: EVENT_FEED_CHANGED };
    emitter.on(feedEvent, this.onFeedChanged);
    const favoriteEvent: emitter.InnerEvent = { eventId: EVENT_FAVORITE_CHANGED };
    emitter.on(favoriteEvent, this.onFavoriteChanged);
  }

  aboutToDisappear(): void {
    emitter.off(EVENT_FEED_CHANGED, this.onFeedChanged);
    emitter.off(EVENT_FAVORITE_CHANGED, this.onFavoriteChanged);
  }

  private reloadFeeds(): void {
    if (this.currentTab === TAB_RECOMMEND) {
      this.feeds = this.store.listAll();
    } else {
      this.feeds = this.store.listFavorited();
    }
    this.activeIndex = 0;
  }

  private switchTab(tab: number): void {
    if (this.currentTab === tab) {
      return;
    }
    this.currentTab = tab;
    this.reloadFeeds();
  }

  private goPublish(pageUrl: string): void {
    router.pushUrl({ url: pageUrl })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'pushUrl %{public}s failed: %{public}s', pageUrl, JSON.stringify(error));
      });
  }

  @Builder
  topTab(tab: number, label: string) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(17)
        .fontWeight(this.currentTab === tab ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.currentTab === tab ? '#111827' : COLOR_TEXT_TERTIARY)
      Divider()
        .width(18)
        .strokeWidth(3)
        .color(COLOR_DANGER)
        .opacity(this.currentTab === tab ? 1 : 0)
        .borderRadius(2)
    }
    .onClick(() => {
      this.switchTab(tab);
    })
  }

  @Builder
  emptyState() {
    Column({ space: 8 }) {
      Text('这里还没有内容')
        .fontSize(15)
        .fontColor(COLOR_TEXT_SECONDARY)
      if (this.currentTab === TAB_FAVORITE) {
        Text('去「推荐」点击收藏感兴趣的攻略吧')
          .fontSize(12)
          .fontColor(COLOR_TEXT_TERTIARY)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column() {
      Row({ space: 22 }) {
        this.topTab(TAB_RECOMMEND, '推荐')
        this.topTab(TAB_FAVORITE, '收藏')
        Blank()
        Stack() {
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(['#FFFFFF'])
        }
        .width(32)
        .height(32)
        .borderRadius(16)
        .backgroundColor('#111827')
        .onClick(() => {
          this.goPublish('pages/GuideEditPage');
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 4, right: 4, bottom: 10 })

      if (this.feeds.length === 0) {
        this.emptyState()
      } else {
        List({ space: 10 }) {
          ForEach(this.feeds, (feed: GuideFeedItem, index: number) => {
            ListItem() {
              GuideFeedCard({
                item: feed,
                isActive: index === this.activeIndex
              })
            }
          }, (feed: GuideFeedItem) => feed.id.toString())
        }
        .width('100%')
        .layoutWeight(1)
        .scrollSnapAlign(ScrollSnapAlign.START)
        .onScrollIndex((start: number, end: number) => {
          this.activeIndex = start;
        })
        .cachedCount(1)
        .edgeEffect(EdgeEffect.Spring)
        .scrollBar(BarState.Off)
        .padding({ left: 12, right: 12, top: 4, bottom: 12 })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: 6 })
    .backgroundColor(COLOR_UNSELECTED)
  }
}
