import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { relationalStore } from '@kit.ArkData';
import { DbHelper } from '../repository/DbHelper';
import { SearchService } from '../services/SearchService';
import { RecommendService } from '../services/RecommendService';
import { AuthService, SavedUser } from '../services/AuthService';
import { CloudBizService, AnnouncementInfo, CloudRecommendInfo, DEFAULT_ANNOUNCEMENTS } from '../services/CloudBizService';
import { SiteRepository } from '../repository/SiteRepository';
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
  @State recommendReasons: string[] = [];
  @State recommendEngine: string = '';
  @State loadingDone: boolean = false;
  @State announcements: AnnouncementInfo[] = [];
  @State savedUser: SavedUser | undefined = undefined;
  private authSvc: AuthService = new AuthService();
  private cloudSvc: CloudBizService = new CloudBizService();

  aboutToAppear(): void {
    this.loadRecommend();
    this.loadAnnouncements();
  }

  onPageShow(): void {
    this.refreshUser();
  }

  async refreshUser(): Promise<void> {
    try {
      this.savedUser = await this.authSvc.loadSaved(getContext(this));
    } catch (error) {
      hilog.warn(0x0000, TAG, 'refreshUser failed: %{public}s', JSON.stringify(error));
    }
  }

  async loadAnnouncements(): Promise<void> {
    try {
      const list: AnnouncementInfo[] = await this.cloudSvc.fetchAnnouncements();
      if (list.length > 0) {
        this.announcements = list;
      } else {
        hilog.info(0x0000, TAG, 'server announcements empty, fallback to local defaults');
        this.announcements = DEFAULT_ANNOUNCEMENTS;
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'loadAnnouncements failed: %{public}s, fallback to local defaults',
        JSON.stringify(error));
      this.announcements = DEFAULT_ANNOUNCEMENTS;
    }
  }

  async loadRecommend(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      let sites: Site[] = [];
      let reasons: string[] = [];
      let engine: string = '';
      const cloudItems: CloudRecommendInfo[] =
        await this.cloudSvc.fetchCloudRecommend(await this.likedSiteIds(store), 5);
      if (cloudItems.length > 0) {
        const repo: SiteRepository = new SiteRepository(store);
        for (let i = 0; i < cloudItems.length; i++) {
          const found: Site | undefined = await repo.getSiteById(cloudItems[i].siteId);
          if (found !== undefined) {
            sites.push(found);
            reasons.push(cloudItems[i].reason);
          }
        }
        engine = '云端 AI';
      }
      if (sites.length === 0) {
        const recSvc: RecommendService = new RecommendService(store);
        sites = await recSvc.getRecommendations(5);
        reasons = [];
        engine = sites.length > 0 ? '本地算法' : '';
        if (sites.length === 0) {
          const svc: SearchService = new SearchService(store);
          const all: Site[] = await svc.filterSites({});
          sites = all.slice(0, 5);
          reasons = [];
          engine = '';
        }
      }
      this.recommendSites = sites;
      this.recommendReasons = reasons;
      this.recommendEngine = engine;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'loadRecommend failed: %{public}s', JSON.stringify(err));
    }
    this.loadingDone = true;
  }

  private async likedSiteIds(store: relationalStore.RdbStore): Promise<number[]> {
    const resultSet = await store.querySql(
      "SELECT DISTINCT site_id FROM behavior_logs WHERE action = 'favorite'", []);
    const ids: number[] = [];
    try {
      while (resultSet.goToNextRow()) {
        ids.push(resultSet.getLong(resultSet.getColumnIndex('site_id')));
      }
    } finally {
      resultSet.close();
    }
    return ids;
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

        if (this.announcements.length > 0) {
          Row({ space: 8 }) {
            Text('公告')
              .fontSize(11)
              .fontColor('#FFFFFF')
              .backgroundColor(COLOR_PRIMARY)
              .borderRadius(4)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            Text(this.announcements[0].title)
              .fontSize(13)
              .fontColor(COLOR_TEXT_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text('›')
              .fontSize(16)
              .fontColor(COLOR_TEXT_TERTIARY)
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .backgroundColor('#F5F3FF')
          .borderRadius(10)
          .margin({ top: 12 })
          .onClick(() => {
            this.showAnnouncement(this.announcements[0]);
          })
        }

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
          GridItem() {
            this.navCell('会员', 'pages/VipPage')
          }
          GridItem() {
            Column() {
              Text(this.savedUser === undefined ? '我的' : `我的·${this.savedUser.username}`)
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .fontColor('#111827')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .justifyContent(FlexAlign.Center)
            .width('100%')
            .height('100%')
            .borderRadius(12)
            .backgroundColor('#F9FAFB')
            .onClick(() => {
              goTo('pages/LoginPage');
            })
          }
        }
        .columnsTemplate('1fr 1fr')
        .rowsTemplate('1fr 1fr 1fr')
        .height(264)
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
          Row() {
            Text('为你推荐')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor('#111827')
              .layoutWeight(1)
            if (this.recommendEngine !== '') {
              Text(this.recommendEngine)
                .fontSize(11)
                .fontColor(this.recommendEngine === '云端 AI' ? '#7C3AED' : COLOR_TEXT_TERTIARY)
                .backgroundColor(this.recommendEngine === '云端 AI' ? '#F5F3FF' : '#F2F4F7')
                .borderRadius(8)
                .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            }
          }
          .width('100%')
          .margin({ top: 24 })
          List({ space: 10 }) {
            ForEach(this.recommendSites, (site: Site, index: number) => {
              ListItem() {
                Column({ space: 6 }) {
                  SiteCard({ site: site })
                  if (index < this.recommendReasons.length && this.recommendReasons[index] !== '') {
                    Text(`AI 理由：${this.recommendReasons[index]}`)
                      .fontSize(12)
                      .fontColor('#7C3AED')
                      .padding({ left: 14, right: 14 })
                  }
                }
                .alignItems(HorizontalAlign.Start)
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

  private showAnnouncement(item: AnnouncementInfo): void {
    AlertDialog.show({
      title: item.title,
      message: item.content,
      primaryButton: {
        value: '知道了',
        action: () => {
        }
      },
      cancel: () => {
      }
    });
  }

  @Builder
  navCell(label: string, route: string) {
    Column() {
      Text(label)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor('#111827')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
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
