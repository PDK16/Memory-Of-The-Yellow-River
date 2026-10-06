import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper } from '../repository/DbHelper';
import { SearchService } from '../services/SearchService';
import { RecommendService } from '../services/RecommendService';
import { Site } from '../model/Site';
import { SiteCard } from '../components/SiteCard';
import { COLOR_PRIMARY, COLOR_TEXT_SECONDARY, COLOR_TEXT_TERTIARY } from '../common/constants/Constants';

const TAG = 'HomePage';

function goTo(route: string): void {
  router.pushUrl({ url: route })
    .catch((error: BusinessError) => {
      hilog.error(0x0000, TAG, 'pushUrl %{public}s failed: %{public}s', route, JSON.stringify(error));
    });
}

@Entry
@Component
struct Index {
  @State recommendSites: Site[] = [];
  @State loadingDone: boolean = false;

  aboutToAppear(): void {
    this.loadRecommend();
  }

  async loadRecommend(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const recSvc: RecommendService = new RecommendService(store);
      let sites: Site[] = await recSvc.getRecommendations(5);
      if (sites.length === 0) {
        const svc: SearchService = new SearchService(store);
        const all: Site[] = await svc.filterSites({});
        sites = all.slice(0, 5);
      }
      this.recommendSites = sites;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'loadRecommend failed: %{public}s', JSON.stringify(err));
    }
    this.loadingDone = true;
  }

  build() {
    Scroll() {
      Column() {
        Text('黄河记忆')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .width('100%')
        Text('黄河文化分布式数字档案')
          .fontSize(13)
          .fontColor(COLOR_TEXT_TERTIARY)
          .width('100%')
          .margin({ top: 4 })

        Grid() {
          GridItem() {
            this.navCell('检索', 'pages/SearchPage')
          }
          GridItem() {
            this.navCell('收藏', 'pages/CollectionPage')
          }
          GridItem() {
            this.navCell('同步', 'pages/SyncPanelPage')
          }
          GridItem() {
            this.navCell('图谱', 'pages/GraphPage')
          }
        }
        .columnsTemplate('1fr 1fr')
        .rowsTemplate('1fr 1fr')
        .height(180)
        .width('100%')
        .margin({ top: 16 })

        Button('进入 3D 数字孪生空间')
          .width('100%')
          .height(48)
          .fontSize(16)
          .backgroundColor(COLOR_PRIMARY)
          .margin({ top: 16 })
          .onClick(() => {
            goTo('pages/TwinScenePage');
          })

        if (this.recommendSites.length > 0) {
          Text('为你推荐')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
            .width('100%')
            .margin({ top: 24 })
          List({ space: 10 }) {
            ForEach(this.recommendSites, (site: Site) => {
              ListItem() {
                SiteCard({ site: site })
              }
            }, (site: Site) => site.id.toString())
          }
          .width('100%')
          .margin({ top: 10 })
        } else if (this.loadingDone) {
          Text('暂无推荐，去检索发现遗址吧')
            .fontSize(13)
            .fontColor(COLOR_TEXT_SECONDARY)
            .width('100%')
            .margin({ top: 24 })
        }

        Text('数据来源')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
          .width('100%')
          .margin({ top: 24 })
        Row() {
          Column({ space: 4 }) {
            Text('遗址照片与基础数据来源一览')
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor('#111827')
            Text('政府门户 / 遗址官网 / 官方媒体')
              .fontSize(12)
              .fontColor(COLOR_TEXT_TERTIARY)
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          Text('→')
            .fontSize(18)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        .width('100%')
        .padding(14)
        .borderRadius(12)
        .backgroundColor('#F9FAFB')
        .margin({ top: 10 })
        .onClick(() => {
          goTo('pages/DataSourcesPage');
        })
      }
      .padding(16)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  navCell(label: string, route: string) {
    Column() {
      Text(label)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#111827')
    }
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height('100%')
    .borderRadius(12)
    .backgroundColor('#F9FAFB')
    .onClick(() => {
      goTo(route);
    })
  }
}
