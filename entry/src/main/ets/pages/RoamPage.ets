import { router } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackButton } from '../components/BackButton';
import { RouteUtil } from '../common/utils/RouteUtil';
import {
  ERAS,
  eraColor,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY
} from '../common/constants/Constants';

const TAG: string = 'RoamPage';
const INK_COLOR: string = '#1A1A1A';

/**
 * 漫游遗址数据模型（坐标与 H5 侧 SITES 数据保持一致）
 */
class RoamSite {
  readonly siteName: string;
  readonly era: string;
  readonly lon: number;
  readonly lat: number;
  readonly flyHeight: number;

  constructor(siteName: string, era: string, lon: number, lat: number, flyHeight: number) {
    this.siteName = siteName;
    this.era = era;
    this.lon = lon;
    this.lat = lat;
    this.flyHeight = flyHeight;
  }
}

/**
 * H5 → 鸿蒙 通信桥：
 * - onCityPicked：H5 点击遗址标记后回传遗址名
 * - onMapError：H5 地图初始化失败时回传错误信息（便于定位环境问题）
 * - onRoamStep：H5 自动漫游每"放大飞入"一站时回传（遗址名 + 序号 + 总数）
 * - onMapReady：H5 地图引擎初始化完成时回传
 * - onViewDetail：H5 详情卡片「查看详情」按钮回传遗址名（暂停漫游 + 跳详情页）
 * 该对象经 Web 组件的 javaScriptProxy 注入到 H5 的 window 上。
 */
class RoamBridgeProxy {
  private onPicked: (name: string) => void;
  private onError: (msg: string) => void;
  private onStep: (name: string, index: number, total: number) => void;
  private onReady: () => void;
  private onDetail: (name: string) => void;

  constructor(onPicked: (name: string) => void, onError: (msg: string) => void,
    onStep: (name: string, index: number, total: number) => void, onReady: () => void,
    onDetail: (name: string) => void) {
    this.onPicked = onPicked;
    this.onError = onError;
    this.onStep = onStep;
    this.onReady = onReady;
    this.onDetail = onDetail;
  }

  public onCityPicked(name: string): void {
    this.onPicked(name);
  }

  public onMapError(msg: string): void {
    this.onError(msg);
  }

  public onRoamStep(name: string, index: number, total: number): void {
    this.onStep(name, index, total);
  }

  public onMapReady(): void {
    this.onReady();
  }

  public onViewDetail(name: string): void {
    this.onDetail(name);
  }
}

/**
 * 遗址漫游按钮数据：App 收录的 35 处黄河流域遗址
 * （与 rawfile/roam/index.html 内 SITES、sites_seed.json 保持一致），
 * 按年代配色，点击飞行到遗址上空。
 */
const ROAM_SITE_LIST: RoamSite[] = [
  new RoamSite('仰韶村遗址', '仰韶', 111.69, 34.76, 90000),
  new RoamSite('庙底沟遗址', '仰韶', 111.2, 34.77, 90000),
  new RoamSite('北阳平遗址', '仰韶', 110.83, 34.52, 90000),
  new RoamSite('西坡遗址', '仰韶', 110.75, 34.55, 90000),
  new RoamSite('函谷关', '周', 110.9, 34.67, 90000),
  new RoamSite('虢国墓地', '周', 111.16, 34.79, 90000),
  new RoamSite('鸿庆寺石窟', '汉唐', 110.75, 34.64, 90000),
  new RoamSite('二里头遗址', '夏商', 112.69, 34.71, 90000),
  new RoamSite('偃师商城', '夏商', 112.79, 34.72, 90000),
  new RoamSite('汉魏洛阳城遗址', '汉唐', 112.6, 34.68, 90000),
  new RoamSite('隋唐洛阳城遗址', '汉唐', 112.46, 34.66, 90000),
  new RoamSite('龙门石窟', '汉唐', 112.47, 34.56, 90000),
  new RoamSite('白马寺', '汉唐', 112.49, 34.73, 90000),
  new RoamSite('东周王城', '周', 112.43, 34.66, 90000),
  new RoamSite('汉函谷关', '汉唐', 112.11, 34.75, 90000),
  new RoamSite('王湾遗址', '仰韶', 112.35, 34.7, 90000),
  new RoamSite('大河村遗址', '仰韶', 113.7, 34.8, 90000),
  new RoamSite('西山遗址', '仰韶', 113.53, 34.88, 90000),
  new RoamSite('王城岗遗址', '龙山', 113.05, 34.42, 90000),
  new RoamSite('新砦遗址', '龙山', 113.5, 34.53, 90000),
  new RoamSite('郑州商城', '夏商', 113.66, 34.75, 90000),
  new RoamSite('小双桥遗址', '夏商', 113.62, 34.86, 90000),
  new RoamSite('双槐树遗址', '仰韶', 113.02, 34.84, 90000),
  new RoamSite('青台遗址', '仰韶', 113.36, 34.8, 90000),
  new RoamSite('巩义宋陵', '宋', 112.97, 34.75, 90000),
  new RoamSite('北宋东京城遗址', '宋', 114.31, 34.79, 90000),
  new RoamSite('州桥遗址', '宋', 114.34, 34.79, 90000),
  new RoamSite('开封铁塔', '宋', 114.36, 34.8, 90000),
  new RoamSite('启封故城', '周', 114.2, 34.78, 90000),
  new RoamSite('鹿台岗遗址', '龙山', 114.75, 34.56, 90000),
  new RoamSite('西水坡遗址', '仰韶', 115.03, 35.76, 90000),
  new RoamSite('戚城遗址', '周', 115.03, 35.71, 90000),
  new RoamSite('高城遗址', '周', 115.4, 35.7, 90000),
  new RoamSite('铁丘遗址', '周', 115.01, 35.72, 90000),
  new RoamSite('仓颉陵', '汉唐', 115.09, 36.06, 90000)
];

/** 年代筛选页签：全部 + 六大年代（与 Constants 的 ERAS 一致） */
const ERA_TABS: string[] = ['全部'].concat(ERAS);

/**
 * 遗址 3D 漫游页：
 * Web 组件加载本地 rawfile/roam/index.html（CesiumJS/Leaflet 双引擎地图），
 * 35 处遗址按年代配色立标；鸿蒙按钮调用 H5 的 window.flyToCity 实现镜头漫游，
 * H5 点击遗址标记后经 roamBridge 把遗址名回传到本页展示。
 */
@Entry
@Component
struct RoamPage {
  @State webReady: boolean = false;
  @State engineReady: boolean = false; // H5 地图引擎（Cesium/Leaflet）初始化完成
  @State pickedSite: string = '';
  @State mapError: string = '';
  @State selectedEra: string = '全部';
  @State isRoaming: boolean = false; // 自动漫游进行中标记
  @State roamLabel: string = ''; // 漫游进度文案（当前遗址 + 序号）
  private targetSiteName: string = ''; // 详情页跳转携带的目标遗址名（定位后清空）
  private pausedForDetail: boolean = false; // 因「查看详情」跳详情页而暂停的自动漫游（返回时恢复）
  private webController: webview.WebviewController = new webview.WebviewController();
  private roamProxy: RoamBridgeProxy = new RoamBridgeProxy(
    (name: string): void => {
      this.pickedSite = name;
    },
    (msg: string): void => {
      this.mapError = msg;
    },
    (name: string, index: number, total: number): void => {
      this.roamLabel = `漫游中：${name}（${index}/${total}）`;
    },
    (): void => {
      this.engineReady = true;
      this.tryFlyToTarget();
    },
    (name: string): void => {
      this.viewSiteDetail(name);
    }
  );

  aboutToAppear(): void {
    const params: Object | undefined = router.getParams();
    if (params === undefined || params === null) {
      return;
    }
    const record: Record<string, Object> = params as Record<string, Object>;
    const raw: Object | undefined = record['siteName'];
    if (typeof raw === 'string' && raw !== '') {
      this.targetSiteName = raw;
    }
  }

  /**
   * 详情页跳转场景：地图引擎就绪后自动定位到目标遗址——
   * 调用 H5 的 mapFlyIn 飞入遗址上空最大视角（3D 引擎 1500m 低空 / 2D 引擎最大瓦片级别），
   * 并经 showSiteCard 弹出该遗址的详情卡片。
   */
  private tryFlyToTarget(): void {
    if (this.targetSiteName === '' || !this.webReady || !this.engineReady) {
      return;
    }
    let target: RoamSite | undefined = undefined;
    for (let i = 0; i < ROAM_SITE_LIST.length; i++) {
      if (ROAM_SITE_LIST[i].siteName === this.targetSiteName) {
        target = ROAM_SITE_LIST[i];
        break;
      }
    }
    const name: string = this.targetSiteName;
    this.targetSiteName = '';
    if (target === undefined) {
      hilog.warn(0x0000, TAG, 'target site not in roam list: %{public}s', name);
      return;
    }
    this.webController.runJavaScript(`mapFlyIn(${target.lon}, ${target.lat}, 3)`)
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'mapFlyIn failed: %{public}s', JSON.stringify(error));
      });
    this.webController.runJavaScript(`showSiteCard('${name}')`)
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'showSiteCard failed: %{public}s', JSON.stringify(error));
      });
    this.pickedSite = name;
  }

  /**
   * 鸿蒙 → H5：调用网页全局 flyToCity(lon, lat, height, duration)
   * 触发地图引擎镜头平滑漫游动画（飞到遗址上空）
   */
  private flyToSite(site: RoamSite): void {
    if (!this.webReady) {
      this.getUIContext().getPromptAction().showToast({ message: '地图加载中，请稍候' });
      return;
    }
    const script: string = `flyToCity(${site.lon}, ${site.lat}, ${site.flyHeight}, 4)`;
    this.webController.runJavaScript(script)
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'runJavaScript failed: %{public}s', JSON.stringify(error));
      });
  }

  /** 按当前选中的年代页签过滤遗址列表 */
  private getSitesOfEra(): RoamSite[] {
    if (this.selectedEra === '全部') {
      return ROAM_SITE_LIST;
    }
    return ROAM_SITE_LIST.filter((site: RoamSite): boolean => site.era === this.selectedEra);
  }

  /**
   * 开始自动漫游：把当前年代筛选出的遗址序列序列化为 JSON 传给 H5，
   * 由 H5 的 startAutoRoam 完成循环动画——
   * 每站先从上一站最大视角缩回正常俯瞰（2.5s）→ 再平滑飞入本遗址放到最大（4s）
   * → 弹详情卡片 + 经 onRoamStep 回传进度 → 驻留约 7s 后进入下一站。
   */
  private startRoam(): void {
    if (!this.webReady) {
      this.getUIContext().getPromptAction().showToast({ message: '地图加载中，请稍候' });
      return;
    }
    const sites: RoamSite[] = this.getSitesOfEra();
    if (sites.length === 0) {
      return;
    }
    let json: string = '[';
    for (let i = 0; i < sites.length; i++) {
      if (i > 0) {
        json += ',';
      }
      json += `{"name":"${sites[i].siteName}","lon":${sites[i].lon},"lat":${sites[i].lat}}`;
    }
    json += ']';
    this.webController.runJavaScript(`startAutoRoam('${json}')`)
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'startAutoRoam failed: %{public}s', JSON.stringify(error));
      });
    this.isRoaming = true;
  }

  /** 停止自动漫游（H5 清除动画定时器并收起详情卡片） */
  private stopRoam(): void {
    this.isRoaming = false;
    if (this.webReady) {
      this.webController.runJavaScript('stopAutoRoam()')
        .catch((error: BusinessError) => {
          hilog.error(0x0000, TAG, 'stopAutoRoam failed: %{public}s', JSON.stringify(error));
        });
    }
  }

  /**
   * H5 详情卡片「查看详情」按钮回调：暂停自动漫游（H5 冻结当前漫游进度），
   * 跳转对应遗址详情页；返回本页时在 onPageShow 中恢复漫游。
   * siteId 与服务端 sites 表自增 id 一致（seed 顺序 1..35，同 ROAM_SITE_LIST 顺序）。
   */
  private viewSiteDetail(name: string): void {
    let siteId: number = -1;
    for (let i = 0; i < ROAM_SITE_LIST.length; i++) {
      if (ROAM_SITE_LIST[i].siteName === name) {
        siteId = i + 1;
        break;
      }
    }
    if (siteId < 0) {
      hilog.warn(0x0000, TAG, 'view detail: site not in roam list: %{public}s', name);
      return;
    }
    this.pausedForDetail = true;
    if (this.webReady) {
      this.webController.runJavaScript('pauseAutoRoam()')
        .catch((error: BusinessError) => {
          hilog.error(0x0000, TAG, 'pauseAutoRoam failed: %{public}s', JSON.stringify(error));
        });
    }
    RouteUtil.goSiteDetail(siteId);
  }

  /** 从遗址详情页返回：恢复因「查看详情」而暂停的自动漫游（H5 从当前站继续） */
  onPageShow(): void {
    if (!this.pausedForDetail) {
      return;
    }
    this.pausedForDetail = false;
    if (this.webReady) {
      this.webController.runJavaScript('resumeAutoRoam()')
        .catch((error: BusinessError) => {
          hilog.error(0x0000, TAG, 'resumeAutoRoam failed: %{public}s', JSON.stringify(error));
        });
    }
  }

  build() {
    Column() {
      // ===== 顶栏 =====
      Row({ space: 12 }) {
        BackButton()
        Column({ space: 2 }) {
          Text('遗址 3D 漫游')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(INK_COLOR)
          Text('Web 组件 + CesiumJS · 35 处黄河流域遗址')
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, top: 12, bottom: 8 })

      // ===== 地图：Web 组件加载本地 rawfile/roam/index.html，右下角悬浮"自动漫游"开关 =====
      Stack({ alignContent: Alignment.BottomEnd }) {
        Web({ src: $rawfile('roam/index.html'), controller: this.webController })
          .javaScriptAccess(true) // 开启 JS 权限，允许执行 H5 脚本
          .domStorageAccess(true) // 允许 H5 使用 DOM 存储
          .javaScriptProxy({ // 将 roamProxy 注入 H5 的 window.roamBridge（H5 → 鸿蒙通道）
            object: this.roamProxy,
            name: 'roamBridge',
            methodList: ['onCityPicked', 'onMapError', 'onRoamStep', 'onMapReady', 'onViewDetail'],
            controller: this.webController
          })
          .onPageEnd(() => {
            this.webReady = true;
            this.tryFlyToTarget();
          })

        // 悬浮按钮：一键开始/停止自动漫游（沿遗址序列自动飞行 + 逐站弹详情卡片）
        Button(this.isRoaming ? '⏹ 停止漫游' : '▶ 开始漫游')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .backgroundColor(this.isRoaming ? '#DC2626' : '#7C3AED')
          .borderRadius(999)
          .height(40)
          .padding({ left: 18, right: 18 })
          .margin({ right: 14, bottom: 14 })
          .shadow({ radius: 8, color: 'rgba(0,0,0,0.3)', offsetY: 2 })
          .onClick(() => {
            if (this.isRoaming) {
              this.stopRoam();
            } else {
              this.startRoam();
            }
          })
      }
      .layoutWeight(1)

      // ===== 双向通信状态条：展示 H5 回传的遗址名 / 错误信息 =====
      Row({ space: 8 }) {
        Text('H5 → 鸿蒙')
          .fontSize(10)
          .fontColor('#FFFFFF')
          .backgroundColor(this.mapError !== '' ? '#DC2626' : '#7C3AED')
          .borderRadius(4)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        if (this.mapError !== '') {
          Text(this.mapError)
            .fontSize(11)
            .fontColor('#DC2626')
            .layoutWeight(1)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        } else {
          Text(this.isRoaming ? this.roamLabel
            : (this.pickedSite === '' ? '点击地图上的遗址标记试试' : `已选中遗址：${this.pickedSite}`))
            .fontSize(12)
            .fontColor(this.isRoaming ? '#7C3AED' : COLOR_TEXT_SECONDARY)
            .fontWeight(this.isRoaming ? FontWeight.Bold : FontWeight.Normal)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Text(this.webReady ? '地图就绪' : '加载中…')
          .fontSize(10)
          .fontColor(COLOR_TEXT_TERTIARY)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 16, right: 16, top: 8 })

      // ===== 年代筛选页签：全部/仰韶/龙山/夏商/周/汉唐/宋 =====
      Scroll() {
        Row({ space: 8 }) {
          ForEach(ERA_TABS, (era: string) => {
            Button(era)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.selectedEra === era ? '#FFFFFF' : COLOR_TEXT_SECONDARY)
              .backgroundColor(this.selectedEra === era
                ? (era === '全部' ? INK_COLOR : eraColor(era))
                : '#F3F4F6')
              .borderRadius(999)
              .height(30)
              .padding({ left: 14, right: 14 })
              .onClick(() => {
                if (this.isRoaming) {
                  this.stopRoam(); // 漫游中切换年代：先停止当前漫游序列
                }
                this.selectedEra = era;
              })
          }, (era: string) => era)
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .margin({ top: 10 })

      // ===== 遗址漫游按钮：按年代配色，点击飞行到遗址上空 =====
      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.getSitesOfEra(), (site: RoamSite) => {
            Button(site.siteName)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .backgroundColor(eraColor(site.era))
              .borderRadius(999)
              .height(36)
              .padding({ left: 14, right: 14 })
              .onClick(() => {
                this.flyToSite(site);
              })
          }, (site: RoamSite) => `${site.siteName}-${site.era}`)
        }
        .padding({ left: 16, right: 16 })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .margin({ top: 8, bottom: 12 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}
