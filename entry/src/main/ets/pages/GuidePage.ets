/**
 * 攻略 Tab 主页面：小红书 + 抖音混合信息流。
 *
 * 布局：
 * 1. 顶部「推荐 / 关注」页签（可切换）+ 右上角发布按钮（+）；
 * 2. 单列攻略卡片信息流（GuideFeedCard），上下滑动浏览；
 *    列表开启 ScrollSnap 吸附（START 对齐），实现"类似抖音"的逐条上下滑切换体验，
 *    当前吸附项作为"激活项"传给卡片（视频攻略仅激活时自动静音播放）；
 * 3. 点击 + 弹出发布选择弹窗：发布文字攻略 / 上传视频攻略。
 *
 * 数据为本地模拟数据（GuideFeedStore），通过 emitter 事件 EVENT_FEED_CHANGED
 * 感知发布页新发布的内容并刷新列表。
 */
import { router } from '@kit.ArkUI';
import { BusinessError, emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { EVENT_FEED_CHANGED, GuideFeedItem } from '../model/GuideFeed';
import { GuideFeedStore } from '../services/GuideFeedStore';
import { GuideFeedCard } from '../components/GuideFeedCard';
import {
  COLOR_DANGER,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'GuidePage';
/** 页签索引：0-推荐 1-关注 */
const TAB_RECOMMEND: number = 0;
const TAB_FOLLOW: number = 1;

@Component
export struct GuidePage {
  /** 当前页签：0-推荐 1-关注 */
  @State currentTab: number = TAB_RECOMMEND;
  /** 当前页签下的信息流条目 */
  @State feeds: GuideFeedItem[] = [];
  /** 当前吸附停留（激活）项索引：视频攻略仅在该项自动播放 */
  @State activeIndex: number = 0;

  private store: GuideFeedStore = GuideFeedStore.getInstance();
  private onFeedChanged = (data: emitter.EventData): void => {
    this.reloadFeeds();
  };

  aboutToAppear(): void {
    this.reloadFeeds();
    // 从业务服务器拉取遗迹官方导览视频（异步，成功后经 EVENT_FEED_CHANGED 事件刷新列表；
    // 服务器不可达时静默跳过，仅展示本地模拟流）
    this.store.loadOfficialVideos();
    const event: emitter.InnerEvent = { eventId: EVENT_FEED_CHANGED };
    emitter.on(event, this.onFeedChanged);
  }

  aboutToDisappear(): void {
    emitter.off(EVENT_FEED_CHANGED, this.onFeedChanged);
  }

  /** 按当前页签重新拉取信息流（发布成功后由事件触发刷新） */
  private reloadFeeds(): void {
    if (this.currentTab === TAB_RECOMMEND) {
      this.feeds = this.store.listAll();
    } else {
      this.feeds = this.store.listFollowed();
    }
    this.activeIndex = 0;
  }

  /** 切换页签 */
  private switchTab(tab: number): void {
    if (this.currentTab === tab) {
      return;
    }
    this.currentTab = tab;
    this.reloadFeeds();
  }

  /** 跳转发布页 */
  private goPublish(pageUrl: string): void {
    router.pushUrl({ url: pageUrl })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'pushUrl %{public}s failed: %{public}s', pageUrl, JSON.stringify(error));
      });
  }

  /** 点击 + 号：弹出发布类型选择弹窗（文字攻略 / 视频攻略） */
  private showPublishSheet(): void {
    ActionSheet.show({
      title: '发布攻略',
      message: '请选择要发布的攻略类型',
      confirm: {
        value: '取消',
        action: (): void => {
        }
      },
      cancel: (): void => {
      },
      sheets: [
        {
          title: '发布文字攻略',
          action: (): void => {
            this.goPublish('pages/PublishTextGuidePage');
          }
        },
        {
          title: '上传视频攻略',
          action: (): void => {
            this.goPublish('pages/PublishVideoGuidePage');
          }
        }
      ]
    });
  }

  /** 顶部页签按钮（选中态：黑色加粗 + 红色下划线） */
  @Builder
  topTab(tab: number, label: string) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(17)
        .fontWeight(this.currentTab === tab ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.currentTab === tab ? '#111827' : COLOR_TEXT_TERTIARY)
      // 选中态红色下划线指示条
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

  /** 空态提示（推荐无数据 / 关注页未关注任何作者） */
  @Builder
  emptyState() {
    Column({ space: 8 }) {
      Text('这里还没有内容')
        .fontSize(15)
        .fontColor(COLOR_TEXT_SECONDARY)
      if (this.currentTab === TAB_FOLLOW) {
        Text('去「推荐」关注感兴趣的黄河旅友吧')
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
      // ---------- 顶部：页签 + 发布按钮 ----------
      Row({ space: 22 }) {
        this.topTab(TAB_RECOMMEND, '推荐')
        this.topTab(TAB_FOLLOW, '关注')
        Blank()
        // 右上角发布按钮（+ 号）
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
          this.showPublishSheet();
        })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 4, right: 4, bottom: 10 })

      // ---------- 信息流 ----------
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
        // 抖音式上下滑：列表项滚动结束后与列表起始处对齐（逐条吸附切换）
        .scrollSnapAlign(ScrollSnapAlign.START)
        // 当前吸附项变化时更新激活索引（视频攻略据此播放/暂停）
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
