import { router, display } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { relationalStore } from '@kit.ArkData';
import { DbHelper } from '../repository/DbHelper';
import { SearchService } from '../services/SearchService';
import { RecommendService } from '../services/RecommendService';
import { AuthService, SavedUser, UserProfile } from '../services/AuthService';
import { CloudSyncService } from '../services/CloudSyncService';
import { CloudBizService, AnnouncementInfo, CloudRecommendInfo, DEFAULT_ANNOUNCEMENTS } from '../services/CloudBizService';
import { SiteRepository } from '../repository/SiteRepository';
import { Site } from '../model/Site';
import { SiteCard } from '../components/SiteCard';
import { COLOR_TEXT_SECONDARY, COLOR_TEXT_TERTIARY } from '../common/constants/Constants';
import { RouteUtil } from '../common/utils/RouteUtil';
import { SiteImageUtil } from '../common/utils/SiteImageUtil';
import { SearchPage } from './SearchPage';
import { CollectionPage } from './CollectionPage';
import { GraphPage } from './GraphPage';
import { GuidePage } from './GuidePage';
import { MyPage } from './MyPage';

const TAG = 'HomePage';
const INK_COLOR: string = '#1A1A1A';
const OCHRE_COLOR: string = '#B45309';
const TAB_INACTIVE_COLOR: string = '#9CA3AF';
const SEAL_RED: string = '#C3272B';
const BRUSH_FONT: string = 'HhjyBrushKai';
const MAX_LIST_COUNT: number = 5;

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
  @State profile: UserProfile | undefined = undefined;
  @State allSites: Site[] = [];
  @State filteredSites: Site[] = [];
  @State activeEra: string = '全部';
  @State heroIndex: number = 0;
  @State currentTab: number = 0;
  @Provide refreshTick: number = 0;
  // 悬浮 AI 小机器人（可拖动，遗址考古造型）
  @State ballX: number = 0;
  @State ballY: number = 0;
  private screenW: number = 0;
  private screenH: number = 0;
  private dragStartX: number = 0;
  private dragStartY: number = 0;
  private authSvc: AuthService = new AuthService();
  private cloudSvc: CloudBizService = new CloudBizService();

  aboutToAppear(): void {
    SiteImageUtil.ensureLoaded(getContext(this));
    const disp: display.Display = display.getDefaultDisplaySync();
    this.screenW = px2vp(disp.width);
    this.screenH = px2vp(disp.height);
    this.ballX = this.screenW - 68;
    this.ballY = this.screenH - 260;
    this.loadRecommend();
    this.loadAnnouncements();
    this.loadAllSites();
  }

  onPageShow(): void {
    this.refreshUser();
    this.refreshTick++;
    // 回到主页时触发云端全量同步（内部 60s 节流；未登录静默跳过）
    CloudSyncService.syncAll(getContext(this)).catch((): void => {
    });
    CloudSyncService.ensureNetworkWatch(getContext(this));
  }

  async refreshUser(): Promise<void> {
    try {
      this.savedUser = await this.authSvc.loadSaved(getContext(this));
      if (this.savedUser !== undefined) {
        this.profile = await this.authSvc.fetchProfile(getContext(this));
      } else {
        this.profile = undefined;
      }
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

  async loadAllSites(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const svc: SearchService = new SearchService(store);
      this.allSites = await svc.filterSites({});
      this.applyEraFilter();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'loadAllSites failed: %{public}s', JSON.stringify(err));
    }
  }

  applyEraFilter(): void {
    let list: Site[] = this.allSites;
    if (this.activeEra !== '全部') {
      list = this.allSites.filter((s: Site) => s.era === this.activeEra);
    }
    this.filteredSites = list.slice(0, MAX_LIST_COUNT);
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

  private heroImage(site: Site): ResourceStr {
    if (site.images.length > 0 && site.images[0].startsWith('https://')) {
      return site.images[0];
    }
    if (SiteImageUtil.hasLocal(site.id)) {
      return $rawfile(SiteImageUtil.localPath(site.id));
    }
    return '';
  }

  private heroMeta(site: Site, index: number): string {
    if (index < this.recommendReasons.length && this.recommendReasons[index] !== '') {
      return this.recommendReasons[index];
    }
    return `${site.era} · ${site.type}`;
  }

  private displayName(): string {
    if (this.profile !== undefined && this.profile.nickname !== '') {
      return this.profile.nickname;
    }
    return this.savedUser === undefined ? '游客' : this.savedUser.username;
  }

  private avatarInitial(): string {
    if (this.profile !== undefined && this.profile.avatarUrl !== '') {
      return this.profile.avatarUrl;
    }
    const name: string = this.displayName();
    return name.length > 0 ? name.substring(0, 1) : '游';
  }

  @Builder
  topAvatar() {
    if (this.avatarInitial().startsWith('http')) {
      Image(this.avatarInitial())
        .width(38)
        .height(38)
        .borderRadius(19)
        .objectFit(ImageFit.Cover)
        .alt($r('app.media.startIcon'))
        .onClick(() => {
          goTo('pages/LoginPage');
        })
    } else {
      Text(this.avatarInitial())
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .width(38)
        .height(38)
        .borderRadius(19)
        .backgroundColor(INK_COLOR)
        .onClick(() => {
          goTo('pages/LoginPage');
        })
    }
  }

  private siteCountOfActiveEra(): number {
    if (this.activeEra === '全部') {
      return this.allSites.length;
    }
    return this.allSites.filter((s: Site) => s.era === this.activeEra).length;
  }

  build() {
    Stack() {
      Tabs({ barPosition: BarPosition.End, index: this.currentTab }) {
        TabContent() {
          this.homeTab()
        }
        .tabBar(this.tabItem(0, '首页', $r('app.media.icon_home')))

        TabContent() {
          SearchPage()
        }
        .tabBar(this.tabItem(1, '检索', $r('app.media.icon_search2')))

        TabContent() {
          CollectionPage()
        }
        .tabBar(this.tabItem(2, '收藏', $r('app.media.icon_collect')))

        TabContent() {
          GuidePage()
        }
        .tabBar(this.tabItem(3, '攻略', $r('app.media.icon_guide')))

        TabContent() {
          GraphPage()
        }
        .tabBar(this.tabItem(4, '图谱', $r('app.media.icon_graph')))

        TabContent() {
          MyPage()
        }
        .tabBar(this.tabItem(5, '我的', $r('app.media.icon_me')))
      }
      .scrollable(false)
      .barMode(BarMode.Fixed)
      .onChange((index: number) => {
        this.currentTab = index;
      })
      .width('100%')
      .height('100%')

      this.floatingAiBall()
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  tabItem(index: number, label: string, icon: Resource) {
    Column({ space: 3 }) {
      Image(icon)
        .width(22)
        .height(22)
        .fillColor(this.currentTab === index ? OCHRE_COLOR : TAB_INACTIVE_COLOR)
      Text(label)
        .fontSize(10)
        .fontWeight(this.currentTab === index ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.currentTab === index ? OCHRE_COLOR : TAB_INACTIVE_COLOR)
    }
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  homeTab() {
    Scroll() {
      Column() {
        // ===== 顶栏：头像 + 问候 + 铃铛 =====
        Row() {
          Row({ space: 10 }) {
            this.topAvatar()
            Text(`你好，${this.displayName()}`)
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#374151')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .onClick(() => {
                goTo('pages/LoginPage');
              })
          }
          .layoutWeight(1)

          Stack({ alignContent: Alignment.TopEnd }) {
            Image($r('app.media.icon_bell'))
              .width(22)
              .height(22)
              .objectFit(ImageFit.Contain)
            if (this.announcements.length > 0) {
              Circle({ width: 8, height: 8 })
                .fill('#EF4444')
                .margin({ top: 1, right: 2 })
            }
          }
          .onClick(() => {
            goTo('pages/NotificationCenterPage');
          })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 14 })

        // ===== 公告条 =====
        if (this.announcements.length > 0) {
          Row({ space: 8 }) {
            Text('公告')
              .fontSize(10)
              .fontColor('#FFFFFF')
              .backgroundColor(INK_COLOR)
              .borderRadius(4)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            Text(this.announcements[0].title)
              .fontSize(12)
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
          .backgroundColor('#F7F7F7')
          .borderRadius(999)
          .margin({ top: 14 })
          .onClick(() => {
            this.showAnnouncement(this.announcements[0]);
          })
        }

        // ===== 大标题：毛笔字 + 黄河小图 =====
        Row({ space: 14 }) {
          Column() {
            Row() {
              Text('探索')
                .fontSize(17)
                .fontFamily(BRUSH_FONT)
                .fontColor('#C9BFA6')
                .letterSpacing(4)
                .margin({ bottom: 7 })
              Text('黄河文明')
                .fontSize(34)
                .fontWeight(FontWeight.Bold)
                .fontFamily(BRUSH_FONT)
                .fontColor('#F7F1E3')
                .letterSpacing(4)
                .textShadow({
                  radius: 10,
                  color: 'rgba(0, 0, 0, 0.45)',
                  offsetX: 0,
                  offsetY: 2
                })
            }
            .alignItems(VerticalAlign.Bottom)

            Row() {
              Text('开启')
                .fontSize(17)
                .fontFamily(BRUSH_FONT)
                .fontColor('#C9BFA6')
                .letterSpacing(4)
                .margin({ bottom: 7 })
              Text('千年之旅')
                .fontSize(34)
                .fontWeight(FontWeight.Bold)
                .fontFamily(BRUSH_FONT)
                .fontColor('#E9C87F')
                .letterSpacing(4)
                .textShadow({
                  radius: 10,
                  color: 'rgba(0, 0, 0, 0.45)',
                  offsetX: 0,
                  offsetY: 2
                })
            }
            .alignItems(VerticalAlign.Bottom)
            .margin({ top: 2 })

            Row({ space: 8 }) {
              Divider()
                .color('rgba(247, 241, 227, 0.55)')
                .strokeWidth(1)
                .width(22)
              Text('九曲安澜 · 华夏源脉')
                .fontSize(12)
                .fontFamily(BRUSH_FONT)
                .fontColor('#E8DFC8')
                .letterSpacing(4)
              Divider()
                .color('rgba(247, 241, 227, 0.55)')
                .strokeWidth(1)
                .width(22)
            }
            .margin({ top: 10 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Stack({ alignContent: Alignment.TopEnd }) {
            Image($rawfile('header/yellow_river_photo.jpg'))
              .objectFit(ImageFit.Cover)
              .width(112)
              .height(112)
              .borderRadius({ topLeft: 12, bottomLeft: 12, topRight: 0, bottomRight: 0 })

            Column() {
              Column() {
                Text('黄')
                  .fontSize(11)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                  .lineHeight(12)
                Text('河')
                  .fontSize(11)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')
                  .lineHeight(12)
              }
              .padding({ left: 3, right: 3, top: 2, bottom: 2 })
              .border({ width: 1, color: 'rgba(255, 255, 255, 0.6)' })
              .borderRadius(2)
            }
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .width(32)
            .height(32)
            .backgroundColor(SEAL_RED)
            .borderRadius(6)
            .rotate({ angle: -4 })
            .shadow({ radius: 8, color: 'rgba(0, 0, 0, 0.4)', offsetX: 1, offsetY: 2 })
            .margin({ top: -6, right: 6 })
          }
          .margin({ top: 4, right: -14 })
        }
        .width('100%')
        .padding({ left: 16, right: 0, top: 14, bottom: 14 })
        .linearGradient({
          angle: 120,
          colors: [
            ['#26313D', 0],
            ['#151D26', 1]
          ]
        })
        .borderRadius(16)
        .clip(true)
        .margin({ top: 24 })

        Row({ space: 6 }) {
          Text('为你推荐')
            .fontSize(12)
            .fontColor(COLOR_TEXT_TERTIARY)
            .letterSpacing(1)
          if (this.recommendEngine !== '') {
            Text(this.recommendEngine)
              .fontSize(10)
              .fontColor(this.recommendEngine === '云端 AI' ? '#7C3AED' : COLOR_TEXT_TERTIARY)
              .backgroundColor(this.recommendEngine === '云端 AI' ? '#F5F3FF' : '#F2F4F7')
              .borderRadius(8)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          }
        }
        .width('100%')
        .margin({ top: 10 })

        // ===== 主视觉：推荐遗址大图轮播（右侧出血）=====
        if (this.recommendSites.length > 0) {
          Swiper() {
            ForEach(this.recommendSites, (site: Site, index: number) => {
              this.heroSlide(site, index)
            }, (site: Site) => site.id.toString())
          }
          .index(this.heroIndex)
          .loop(true)
          .autoPlay(true)
          .interval(4500)
          .indicator(false)
          .width('100%')
          .height(400)
          .borderRadius(36)
          .margin({ top: 20 })
          .onChange((index: number) => {
            this.heroIndex = index;
          })

          // ===== 分页圆点 =====
          Row({ space: 6 }) {
            ForEach(this.recommendSites, (site: Site, index: number) => {
              if (index === this.heroIndex) {
                Row()
                  .width(18)
                  .height(5)
                  .borderRadius(3)
                  .backgroundColor(INK_COLOR)
              } else {
                Circle({ width: 5, height: 5 })
                  .fill('#D4D4D4')
              }
            }, (site: Site) => `${site.id}-${this.heroIndex}`)
          }
          .justifyContent(FlexAlign.Center)
          .width('100%')
          .margin({ top: 14 })
        }

        // ===== 遗址 3D 漫游入口（Web 组件 + CesiumJS/Leaflet 双引擎地图） =====
        Button('开启遗址 3D 漫游')
          .width('100%')
          .height(50)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#111827')
          .borderRadius(999)
          .margin({ top: 12 })
          .onClick(() => {
            goTo('pages/RoamPage');
          })

        // ===== 全部遗址列表 =====
        if (this.filteredSites.length > 0) {
          Row() {
            Text('全部遗址')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(INK_COLOR)
              .layoutWeight(1)
            Text(`${this.siteCountOfActiveEra()} 处`)
              .fontSize(12)
              .fontColor(COLOR_TEXT_TERTIARY)
          }
          .width('100%')
          .alignItems(VerticalAlign.Bottom)
          .margin({ top: 30 })

          List({ space: 12 }) {
            ForEach(this.filteredSites, (site: Site) => {
              ListItem() {
                SiteCard({ site: site })
              }
            }, (site: Site) => `${site.id}-${this.activeEra}`)
          }
          .width('100%')
          .margin({ top: 12 })
          .scrollBar(BarState.Off)

          if (this.siteCountOfActiveEra() > MAX_LIST_COUNT) {
            Text('查看更多遗址 ›')
              .fontSize(13)
              .fontColor(COLOR_TEXT_SECONDARY)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 14, bottom: 6 })
              .onClick(() => {
                this.currentTab = 1;
              })
          }
        } else if (this.loadingDone && this.allSites.length === 0) {
          Text('暂无遗址数据，请先同步数据')
            .fontSize(13)
            .fontColor(COLOR_TEXT_SECONDARY)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 30 })
        }

        // ===== 数据来源 =====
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
        .backgroundColor('#FAFAFA')
        .margin({ top: 30, bottom: 30 })
        .onClick(() => {
          goTo('pages/DataSourcesPage');
        })
      }
      .padding({ left: 20, right: 20 })
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  floatingAiBall() {
    // 遗址考古小机器人造型：青铜渐变圆底 + 考古探测天线 + 象牙白机器人脸 + "AI"胸牌
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        // 探测天线（顶端信号灯 + 天线杆）
        Circle({ width: 4, height: 4 })
          .fill('#F5C97B')
        Rect({ width: 1.5, height: 4, radiusWidth: 0.75, radiusHeight: 0.75 })
          .fill('#F7EBD3')
        // 机器人头部：圆角方脸 + 双眼 + 嘴
        Column({ space: 2.5 }) {
          Row({ space: 5 }) {
            Circle({ width: 4.5, height: 4.5 })
              .fill('#3B2410')
            Circle({ width: 4.5, height: 4.5 })
              .fill('#3B2410')
          }
          Rect({ width: 8, height: 1.5, radiusWidth: 0.75, radiusHeight: 0.75 })
            .fill('#3B2410')
        }
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .width(25)
        .height(15)
        .borderRadius(6)
        .backgroundColor('#F7EBD3')
        .margin({ top: 1.5 })
        // 机身胸牌：深青铜屏幕显示"AI"
        Text('AI')
          .fontSize(7)
          .fontWeight(FontWeight.Bold)
          .fontColor('#F7EBD3')
          .backgroundColor('#6B4420')
          .borderRadius(4)
          .padding({ left: 5, right: 5, top: 2, bottom: 2 })
          .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Center)
    }
    .width(52)
    .height(52)
    .borderRadius(26)
    .linearGradient({ angle: 160, colors: [['#9C6B30', 0.0], ['#4A2E12', 1.0]] })
    .border({ width: 1.5, color: 'rgba(247,235,211,0.55)' })
    .shadow({ radius: 14, color: 'rgba(74,46,18,0.4)', offsetX: 0, offsetY: 4 })
    .position({ x: this.ballX, y: this.ballY })
    .onClick(() => {
      goTo('pages/AiChatPage');
    })
    .gesture(
      PanGesture({ fingers: 1 })
        .onActionStart((event: GestureEvent) => {
          this.dragStartX = this.ballX;
          this.dragStartY = this.ballY;
        })
        .onActionUpdate((event: GestureEvent) => {
          this.ballX = this.dragStartX + event.offsetX;
          this.ballY = this.dragStartY + event.offsetY;
        })
        .onActionEnd(() => {
          this.ballX = Math.min(Math.max(this.ballX, 8), this.screenW - 60);
          this.ballY = Math.min(Math.max(this.ballY, 64), this.screenH - 130);
        })
    )
  }

  @Builder
  heroSlide(site: Site, index: number) {
    Stack() {
      if (this.heroImage(site) !== '') {
        Image(this.heroImage(site))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .alt($r('app.media.startIcon'))
      }      Column() {
        Row() {
          Text(`📍 ${site.city}`)
            .fontSize(12)
            .fontColor('#FFFFFF')
            .backgroundColor('rgba(0,0,0,0.35)')
            .borderRadius(999)
            .padding({ left: 10, right: 10, top: 5, bottom: 5 })
        }
        .margin({ top: 18, left: 18 })

        Blank()

        Column({ space: 8 }) {
          Text(site.name)
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.heroMeta(site, index))
            .fontSize(12)
            .fontColor('rgba(255,255,255,0.85)')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('探索遗址 →')
            .fontSize(13)
            .fontColor('#FFFFFF')
            .borderRadius(999)
            .border({ width: 1, color: 'rgba(255,255,255,0.7)' })
            .padding({ left: 14, right: 14, top: 7, bottom: 7 })
            .margin({ top: 6 })
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 20, right: 20, bottom: 20 })
      }
      .width('100%')
      .height('100%')
      .linearGradient({
        angle: 180,
        colors: [['rgba(0,0,0,0)', 0.0], ['rgba(0,0,0,0)', 0.45], ['rgba(0,0,0,0.6)', 1.0]]
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#2E3A46')
    .onClick(() => {
      RouteUtil.goSiteDetail(site.id);
    })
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
}
