import { ThemeNode, ThemeEdge } from '../model/Theme';
import { Site } from '../model/Site';
import { RouteUtil } from '../common/utils/RouteUtil';

interface GraphNodePos {
  x: number;
  y: number;
  r: number;
  id: number;
}

const MIN_SCALE: number = 1;
const MAX_SCALE: number = 3;
const SCALE_STEP: number = 0.25;
const CANVAS_HEIGHT: number = 320;

@Component
export struct KnowledgeGraphCanvas {
  @Prop @Watch('onDataChange') themes: ThemeNode[] = [];
  @Prop @Watch('onDataChange') edges: ThemeEdge[] = [];
  @Prop @Watch('onDataChange') sites: Site[] = [];
  @State private zoomed: boolean = false;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private nodePositions: GraphNodePos[] = [];
  private canvasReady: boolean = false;
  private graphScale: number = MIN_SCALE;
  private offsetX: number = 0;
  private offsetY: number = 0;
  private panStartX: number = 0;
  private panStartY: number = 0;

  onDataChange(): void {
    if (this.canvasReady) {
      this.drawGraph();
    }
  }

  zoomIn(): void {
    this.graphScale = Math.min(MAX_SCALE, this.graphScale + SCALE_STEP);
    this.zoomed = this.graphScale > MIN_SCALE + 0.001;
    this.clampOffsets();
    this.drawGraph();
  }

  zoomOut(): void {
    this.graphScale = Math.max(MIN_SCALE, this.graphScale - SCALE_STEP);
    if (this.graphScale <= MIN_SCALE + 0.001) {
      this.graphScale = MIN_SCALE;
      this.zoomed = false;
      this.offsetX = 0;
      this.offsetY = 0;
    } else {
      this.clampOffsets();
    }
    this.drawGraph();
  }

  // 实测：ctx.width/height 本身就是 vp 单位（326.86 × 320），直接使用即可
  private canvasWidthVp(): number {
    return this.ctx.width;
  }

  private canvasHeightVp(): number {
    return this.ctx.height;
  }

  private clampOffsets(): void {
    const w: number = this.canvasWidthVp();
    const h: number = this.canvasHeightVp();
    const maxX: number = Math.max(0, w * (this.graphScale - MIN_SCALE) / 2);
    const maxY: number = Math.max(0, h * (this.graphScale - MIN_SCALE) / 2);
    this.offsetX = Math.max(-maxX, Math.min(maxX, this.offsetX));
    this.offsetY = Math.max(-maxY, Math.min(maxY, this.offsetY));
  }

  private siteName(siteId: number): string {
    for (let i = 0; i < this.sites.length; i++) {
      if (this.sites[i].id === siteId) {
        return this.sites[i].name;
      }
    }
    return '遗址' + siteId.toString();
  }

  drawGraph(): void {
    const w: number = this.canvasWidthVp();
    const h: number = this.canvasHeightVp();
    if (w <= 0 || h <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, w, h);
    this.ctx.fillStyle = '#FFFFFF';
    this.ctx.fillRect(0, 0, w, h);
    this.nodePositions = [];

    // 缩放 + 平移变换（以画布中心为基准）
    this.ctx.save();
    // 显式裁剪：缩放/拖动后的绘制严格限制在画布区域内，不遮挡页面下方内容
    this.ctx.beginPath();
    this.ctx.rect(0, 0, w, h);
    this.ctx.clip();
    this.ctx.translate(w / 2 + this.offsetX, h / 2 + this.offsetY);
    this.ctx.scale(this.graphScale, this.graphScale);
    this.ctx.translate(-w / 2, -h / 2);

    const themeCount: number = this.themes.length;
    const themePos: number[] = [];
    for (let i = 0; i < themeCount; i++) {
      const x: number = (i + 0.5) / Math.max(themeCount, 1) * w;
      const y: number = 60;
      const r: number = 12 + Math.min(10, this.themes[i].count);
      themePos.push(x);
      this.nodePositions.push({ x: x, y: y, r: r, id: -this.themes[i].id });
    }

    const siteIds: number[] = [];
    for (let i = 0; i < this.edges.length; i++) {
      const sid: number = this.edges[i].siteId;
      if (!siteIds.includes(sid)) {
        siteIds.push(sid);
      }
    }
    const sitePosMap: number[] = [];
    const siteCount: number = siteIds.length;
    for (let i = 0; i < siteCount; i++) {
      const x: number = (i + 0.5) / Math.max(siteCount, 1) * w;
      const y: number = 220;
      sitePosMap.push(x);
      this.nodePositions.push({ x: x, y: y, r: 8, id: siteIds[i] });
    }

    this.ctx.strokeStyle = 'rgba(0,0,0,0.25)';
    this.ctx.lineWidth = 1.5;
    for (let i = 0; i < this.edges.length; i++) {
      const themeIdx: number = this.indexOfTheme(this.edges[i].themeId);
      const siteIdx: number = siteIds.indexOf(this.edges[i].siteId);
      if (themeIdx < 0 || siteIdx < 0) {
        continue;
      }
      this.ctx.beginPath();
      this.ctx.moveTo(themePos[themeIdx], 60);
      this.ctx.lineTo(sitePosMap[siteIdx], 220);
      this.ctx.stroke();
    }

    this.ctx.textAlign = 'center';
    for (let i = 0; i < themeCount; i++) {
      const x: number = themePos[i];
      const r: number = 12 + Math.min(10, this.themes[i].count);
      this.ctx.beginPath();
      this.ctx.fillStyle = '#8B5CF6';
      this.ctx.arc(x, 60, r, 0, Math.PI * 2);
      this.ctx.fill();
      this.ctx.fillStyle = '#FFFFFF';
      this.ctx.font = 'bold 11px sans-serif';
      this.ctx.fillText(this.themes[i].count.toString(), x, 64);
      this.ctx.fillStyle = '#5B21B6';
      this.ctx.font = '12px sans-serif';
      this.ctx.fillText(this.themes[i].name, x, 60 + r + 16);
    }
    for (let i = 0; i < siteCount; i++) {
      const x: number = sitePosMap[i];
      this.ctx.beginPath();
      this.ctx.fillStyle = '#3182CE';
      this.ctx.arc(x, 220, 8, 0, Math.PI * 2);
      this.ctx.fill();
      this.ctx.fillStyle = '#374151';
      this.ctx.font = '11px sans-serif';
      this.ctx.fillText(this.siteName(siteIds[i]), x, 220 + 22);
    }
    this.ctx.restore();
  }

  private indexOfTheme(themeId: number): number {
    for (let i = 0; i < this.themes.length; i++) {
      if (this.themes[i].id === themeId) {
        return i;
      }
    }
    return -1;
  }

  private onClickHit(x: number, y: number): void {
    // 屏幕坐标 → 图形坐标（逆变换），均为 vp 单位
    const w: number = this.canvasWidthVp();
    const h: number = this.canvasHeightVp();
    const gx: number = (x - w / 2 - this.offsetX) / this.graphScale + w / 2;
    const gy: number = (y - h / 2 - this.offsetY) / this.graphScale + h / 2;
    for (let i = 0; i < this.nodePositions.length; i++) {
      const n: GraphNodePos = this.nodePositions[i];
      const dx: number = n.x - gx;
      const dy: number = n.y - gy;
      if (dx * dx + dy * dy <= (n.r + 4) * (n.r + 4)) {
        if (n.id > 0) {
          RouteUtil.goSiteDetail(n.id);
        }
        return;
      }
    }
  }

  build() {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.End }) {
        Canvas(this.ctx)
          .width('100%')
          .height(CANVAS_HEIGHT)
          .onReady(() => {
            this.canvasReady = true;
            this.drawGraph();
          })
          .onClick((event: ClickEvent) => {
            this.onClickHit(event.x, event.y);
          })

        // 放大后才出现的拖拽层：按住拖动查看放大部分，点击穿透到画布
        if (this.zoomed) {
          Column()
            .width('100%')
            .height('100%')
            .hitTestBehavior(HitTestMode.Transparent)
            .gesture(
              PanGesture({ fingers: 1 })
                .onActionStart((event: GestureEvent) => {
                  this.panStartX = this.offsetX;
                  this.panStartY = this.offsetY;
                })
                .onActionUpdate((event: GestureEvent) => {
                  this.offsetX = this.panStartX + event.offsetX;
                  this.offsetY = this.panStartY + event.offsetY;
                  this.clampOffsets();
                  this.drawGraph();
                })
            )
        }

        // ===== 圆形 + / − 缩放按钮 =====
        Column({ space: 10 }) {
          Stack() {
            Column()
              .width(34)
              .height(34)
              .borderRadius(17)
              .backgroundColor('#FFFFFF')
              .shadow({ radius: 6, color: 'rgba(0,0,0,0.18)', offsetX: 0, offsetY: 2 })
            Text('+')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#374151')
          }
          .onClick(() => {
            this.zoomIn();
          })

          Stack() {
            Column()
              .width(34)
              .height(34)
              .borderRadius(17)
              .backgroundColor('#FFFFFF')
              .shadow({ radius: 6, color: 'rgba(0,0,0,0.18)', offsetX: 0, offsetY: 2 })
            Text('-')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#374151')
          }
          .onClick(() => {
            this.zoomOut();
          })
        }
        .margin({ right: 10 })
      }
      .width('100%')
      .height(CANVAS_HEIGHT)
      .clip(true)

      Text('点 + / − 缩放图谱，放大后按住图谱拖动查看')
        .fontSize(11)
        .fontColor('#9CA3AF')
        .width('100%')
        .textAlign(TextAlign.Center)
        .padding({ left: 8, right: 8, bottom: 6 })
    }
    .width('100%')
  }
}
