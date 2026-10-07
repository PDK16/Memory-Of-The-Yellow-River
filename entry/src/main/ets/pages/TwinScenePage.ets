import { router } from '@kit.ArkUI';
import { Scene } from '@kit.ArkGraphics3D';
import { fileUri } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper } from '../repository/DbHelper';
import { SiteRepository, SiteFilters } from '../repository/SiteRepository';
import { Site } from '../model/Site';
import { TwinService, TwinMarker, FlyPoint } from '../services/TwinService';
import { AssetSyncService, SceneAsset } from '../services/AssetSyncService';
import { GeoPoint } from '../common/utils/GeoJsonParser';
import { RouteUtil } from '../common/utils/RouteUtil';
import {
  ERAS,
  eraColor,
  COLOR_PRIMARY,
  COLOR_TEXT_PRIMARY,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_SELECTED,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'TwinScenePage';

interface ScreenMarker {
  x: number;
  y: number;
  marker: TwinMarker;
}

@Entry
@Component
struct TwinScenePage {
  @State sceneChecked: boolean = false;
  @State sceneOk: boolean = false;
  @State sceneUri: string = '';
  @State sceneBadge: string = '';
  @State currentEra: string = '全部';
  @State visibleMarkers: TwinMarker[] = [];
  @State flying: boolean = false;
  @State flyText: string = '';
  @State focusSiteId: number = -1;
  @State focusName: string = '';
  private svc: TwinService = new TwinService();
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private canvasCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private screenMarkers: ScreenMarker[] = [];
  private flyTimer: number = -1;
  private dwell: number = 0;

  aboutToAppear(): void {
    this.focusSiteId = RouteUtil.parseSiteId(router.getParams());
    this.initData();
    this.initScene();
  }

  aboutToDisappear(): void {
    this.stopFly();
  }

  async initData(): Promise<void> {
    try {
      await this.svc.loadRiverPath(getContext(this));
    } catch (error) {
      hilog.error(0x0000, TAG, 'loadRiverPath failed: %{public}s', JSON.stringify(error));
    }
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: SiteRepository = new SiteRepository(store);
      const filters: SiteFilters = {};
      const sites: Site[] = await repo.querySites(filters);
      for (let i = 0; i < sites.length; i++) {
        this.svc.addSiteMarker(sites[i].id, sites[i].name, sites[i].era,
          sites[i].lng, sites[i].lat);
        if (sites[i].id === this.focusSiteId) {
          this.focusName = sites[i].name;
        }
      }
      hilog.info(0x0000, TAG, 'markers=%{public}d', this.svc.markerCount());
    } catch (error) {
      hilog.error(0x0000, TAG, 'loadSites failed: %{public}s', JSON.stringify(error));
    }
    this.refreshMarkers();
  }

  async initScene(): Promise<void> {
    // 先决策后渲染：云端资产可用则首帧即渲染云端场景，避免 Component3D 场景参数动态切换
    let asset: SceneAsset | undefined = undefined;
    try {
      const svc: AssetSyncService = new AssetSyncService();
      asset = await svc.ensureLatestScene(getContext(this));
    } catch (error) {
      hilog.warn(0x0000, TAG, 'cloud scene sync skipped: %{public}s', JSON.stringify(error));
    }
    if (asset !== undefined && asset.sceneUri !== '') {
      const badge: string = asset.fromCloud ?
        `云端场景 v${asset.version}` : `缓存场景 v${asset.version}`;
      hilog.info(0x0000, TAG, 'scene source: %{public}s (%{public}s)',
        fileUri.getUriFromPath(asset.sceneUri), badge);
      this.probeScene(asset.sceneUri, badge);
      return;
    }
    this.probeScene($rawfile('scene/yellow_river.glb'), '内置场景');
  }

  probeScene(sceneUri: ResourceStr, badge: string): void {
    Scene.load(sceneUri)
      .then((scene: Scene) => {
        this.sceneUri = typeof sceneUri === 'string' ? sceneUri : '';
        this.sceneBadge = badge;
        this.sceneOk = true;
        this.sceneChecked = true;
        hilog.info(0x0000, TAG, 'scene probe ok (%{public}s)', badge);
      })
      .catch((err: BusinessError) => {
        this.sceneOk = false;
        this.sceneChecked = true;
        hilog.error(0x0000, TAG, 'scene probe failed %{public}d %{public}s',
          err.code, err.message);
      });
  }

  refreshMarkers(): void {
    this.visibleMarkers = this.svc.getVisibleMarkers();
    this.drawMap();
  }

  setEra(era: string): void {
    this.currentEra = era;
    this.svc.setTimeEra(era);
    this.refreshMarkers();
  }

  toggleFly(): void {
    if (this.flying) {
      this.stopFly();
    } else {
      this.svc.startFlyOver();
      this.flying = true;
      this.flyText = '漫游中…';
      this.flyTimer = setInterval((): void => {
        this.flyStep();
      }, 500);
    }
  }

  stopFly(): void {
    if (this.flyTimer >= 0) {
      clearInterval(this.flyTimer);
      this.flyTimer = -1;
    }
    this.svc.stopFlyOver();
    this.flying = false;
    this.flyText = '';
    this.dwell = 0;
  }

  flyStep(): void {
    if (this.dwell > 0) {
      this.dwell--;
      return;
    }
    const p: FlyPoint | undefined = this.svc.advanceFly();
    if (p === undefined) {
      this.stopFly();
      return;
    }
    if (p.marker !== undefined) {
      this.flyText = `途经 ${p.marker.name}（${p.marker.era}）`;
      this.dwell = 4;
    } else {
      this.flyText = `漫游中…（${p.lng.toFixed(2)}, ${p.lat.toFixed(2)}）`;
    }
  }

  private bounds(): number[] {
    let minLng = 180;
    let maxLng = -180;
    let minLat = 90;
    let maxLat = -90;
    const riverPath: GeoPoint[][] = this.svc.getRiverPath();
    for (let i = 0; i < riverPath.length; i++) {
      for (let j = 0; j < riverPath[i].length; j++) {
        minLng = Math.min(minLng, riverPath[i][j].lng);
        maxLng = Math.max(maxLng, riverPath[i][j].lng);
        minLat = Math.min(minLat, riverPath[i][j].lat);
        maxLat = Math.max(maxLat, riverPath[i][j].lat);
      }
    }
    for (let i = 0; i < this.visibleMarkers.length; i++) {
      minLng = Math.min(minLng, this.visibleMarkers[i].lng);
      maxLng = Math.max(maxLng, this.visibleMarkers[i].lng);
      minLat = Math.min(minLat, this.visibleMarkers[i].lat);
      maxLat = Math.max(maxLat, this.visibleMarkers[i].lat);
    }
    if (minLng > maxLng || minLat > maxLat) {
      return [110, 116, 34, 36];
    }
    return [minLng, maxLng, minLat, maxLat];
  }

  drawMap(): void {
    const ctx = this.canvasCtx;
    const w: number = ctx.width;
    const h: number = ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    const b: number[] = this.bounds();
    const minLng: number = b[0];
    const maxLng: number = b[1];
    const minLat: number = b[2];
    const maxLat: number = b[3];
    const pad: number = 34;
    const xSpan: number = Math.max(maxLng - minLng, 0.01);
    const ySpan: number = Math.max(maxLat - minLat, 0.01);
    const scaleX = (lng: number): number => pad + (lng - minLng) / xSpan * (w - pad * 2);
    const scaleY = (lat: number): number => pad + (maxLat - lat) / ySpan * (h - pad * 2);

    ctx.clearRect(0, 0, w, h);
    ctx.fillStyle = '#F3F6F2';
    ctx.fillRect(0, 0, w, h);

    const riverPath: GeoPoint[][] = this.svc.getRiverPath();
    ctx.strokeStyle = '#3182CE';
    ctx.lineWidth = 4;
    ctx.lineCap = 'round';
    for (let i = 0; i < riverPath.length; i++) {
      ctx.beginPath();
      for (let j = 0; j < riverPath[i].length; j++) {
        const x: number = scaleX(riverPath[i][j].lng);
        const y: number = scaleY(riverPath[i][j].lat);
        if (j === 0) {
          ctx.moveTo(x, y);
        } else {
          ctx.lineTo(x, y);
        }
      }
      ctx.stroke();
    }

    this.screenMarkers = [];
    for (let i = 0; i < this.visibleMarkers.length; i++) {
      const m: TwinMarker = this.visibleMarkers[i];
      const x: number = scaleX(m.lng);
      const y: number = scaleY(m.lat);
      const isFocus: boolean = m.siteId === this.focusSiteId;
      const r: number = isFocus ? 12 : 8;
      this.screenMarkers.push({ x: x, y: y, marker: m });
      ctx.font = isFocus ? 'bold 12px sans-serif' : '11px sans-serif';
      ctx.beginPath();
      ctx.fillStyle = eraColor(m.era);
      ctx.arc(x, y, r, 0, Math.PI * 2);
      ctx.fill();
      if (isFocus) {
        ctx.beginPath();
        ctx.strokeStyle = COLOR_PRIMARY;
        ctx.lineWidth = 3;
        ctx.arc(x, y, 17, 0, Math.PI * 2);
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(x, y, r, 0, Math.PI * 2);
      }
      ctx.strokeStyle = '#FFFFFF';
      ctx.lineWidth = 2;
      ctx.stroke();
      ctx.fillStyle = '#374151';
      ctx.fillText(m.name, x - 20, y + (isFocus ? 22 : 20));
    }
  }

  onCanvasClick(x: number, y: number): void {
    for (let i = 0; i < this.screenMarkers.length; i++) {
      const s: ScreenMarker = this.screenMarkers[i];
      const dx: number = s.x - x;
      const dy: number = s.y - y;
      if (dx * dx + dy * dy <= 24 * 24) {
        RouteUtil.goSiteDetail(s.marker.siteId);
        return;
      }
    }
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 12 }) {
        Text('返回')
          .fontSize(14)
          .fontColor(COLOR_TEXT_PRIMARY)
          .onClick(() => {
            this.stopFly();
            router.back();
          })
        Text('黄河数字孪生')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT_PRIMARY)
          .layoutWeight(1)
      }
      .width('100%')

      if (this.focusSiteId > 0 && this.focusName !== '') {
        Text(`已定位：${this.focusName}`)
          .fontSize(13)
          .fontColor(COLOR_PRIMARY)
          .backgroundColor(COLOR_SELECTED)
          .borderRadius(12)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .alignSelf(ItemAlign.Start)
      }

      Stack() {
        Canvas(this.canvasCtx)
          .width('100%')
          .height('100%')
          .onReady(() => {
            this.drawMap();
          })
          .onClick((event: ClickEvent) => {
            this.onCanvasClick(event.x, event.y);
          })
        if (this.sceneChecked && this.sceneOk) {
          if (this.sceneUri !== '') {
            Component3D({ scene: this.sceneUri, modelType: ModelType.TEXTURE })
              .width('100%')
              .height('100%')
              .renderWidth('100%')
              .renderHeight('100%')
          } else {
            Component3D({ scene: $rawfile('scene/yellow_river.glb'), modelType: ModelType.TEXTURE })
              .width('100%')
              .height('100%')
              .renderWidth('100%')
              .renderHeight('100%')
          }
        }
        if (this.sceneChecked && !this.sceneOk) {
          Text('3D 场景不可用，已切换 2D 拓扑视图')
            .fontSize(12)
            .fontColor(COLOR_TEXT_TERTIARY)
            .backgroundColor('#FFFFFF')
            .borderRadius(10)
            .padding(6)
        }
        if (this.sceneOk && this.sceneBadge !== '') {
          Text(this.sceneBadge)
            .fontSize(11)
            .fontColor(COLOR_TEXT_SECONDARY)
            .backgroundColor('#FFFFFF')
            .borderRadius(10)
            .padding({ left: 8, right: 8, top: 3, bottom: 3 })
            .position({ x: 8, y: 8 })
        }
      }
      .width('100%')
      .height('55%')
      .borderRadius(12)
      .backgroundColor('#F3F6F2')

      Scroll() {
        Row({ space: 8 }) {
          Text('全部')
            .fontSize(13)
            .fontColor(this.currentEra === '全部' ? COLOR_PRIMARY : COLOR_TEXT_SECONDARY)
            .backgroundColor(this.currentEra === '全部' ? COLOR_SELECTED : COLOR_UNSELECTED)
            .borderRadius(14)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .onClick(() => {
              this.setEra('全部');
            })
          ForEach(ERAS, (era: string) => {
            Text(era)
              .fontSize(13)
              .fontColor(this.currentEra === era ? COLOR_PRIMARY : COLOR_TEXT_SECONDARY)
              .backgroundColor(this.currentEra === era ? COLOR_SELECTED : COLOR_UNSELECTED)
              .borderRadius(14)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .onClick(() => {
                this.setEra(era);
              })
          }, (era: string) => era + (this.currentEra === era ? '_on' : '_off'))
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')

      Row({ space: 10 }) {
        ForEach(ERAS, (era: string) => {
          Row({ space: 4 }) {
            Circle({ width: 8, height: 8 }).fill(eraColor(era))
            Text(era)
              .fontSize(11)
              .fontColor(COLOR_TEXT_SECONDARY)
          }
        }, (era: string) => 'legend_' + era)
      }
      .width('100%')

      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.visibleMarkers, (m: TwinMarker) => {
            Text(m.name)
              .fontSize(12)
              .fontColor(m.siteId === this.focusSiteId ? COLOR_PRIMARY : COLOR_TEXT_SECONDARY)
              .backgroundColor(m.siteId === this.focusSiteId ? COLOR_SELECTED : COLOR_UNSELECTED)
              .borderRadius(12)
              .padding({ left: 10, right: 10, top: 5, bottom: 5 })
              .onClick(() => {
                RouteUtil.goSiteDetail(m.siteId);
              })
          }, (m: TwinMarker) => m.siteId.toString() + (m.siteId === this.focusSiteId ? '_f' : ''))
        }
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .layoutWeight(1)

      Row({ space: 12 }) {
        Button(this.flying ? '停止漫游' : '沉浸漫游')
          .backgroundColor(this.flying ? COLOR_UNSELECTED : COLOR_PRIMARY)
          .fontColor(this.flying ? COLOR_TEXT_PRIMARY : Color.White)
          .onClick(() => {
            this.toggleFly();
          })
        if (this.flyText !== '') {
          Text(this.flyText)
            .fontSize(12)
            .fontColor(COLOR_PRIMARY)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width('100%')
    }
    .padding(16)
    .width('100%')
    .height('100%')
  }
}
