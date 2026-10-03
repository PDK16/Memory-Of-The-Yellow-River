import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ThemeNode, ThemeEdge } from '../model/Theme';
import { Site } from '../model/Site';

const TAG = 'KnowledgeGraphCanvas';

interface GraphNodePos {
  x: number;
  y: number;
  r: number;
  id: number;
}

@Component
export struct KnowledgeGraphCanvas {
  @Prop themes: ThemeNode[] = [];
  @Prop edges: ThemeEdge[] = [];
  @Prop sites: Site[] = [];
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private nodePositions: GraphNodePos[] = [];

  private siteName(siteId: number): string {
    for (let i = 0; i < this.sites.length; i++) {
      if (this.sites[i].id === siteId) {
        return this.sites[i].name;
      }
    }
    return '遗址' + siteId.toString();
  }

  drawGraph(): void {
    const w: number = this.ctx.width;
    const h: number = this.ctx.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    this.ctx.clearRect(0, 0, w, h);
    this.ctx.fillStyle = '#FFFFFF';
    this.ctx.fillRect(0, 0, w, h);
    this.nodePositions = [];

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
    this.ctx.font = '12px sans-serif';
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
    for (let i = 0; i < this.nodePositions.length; i++) {
      const n: GraphNodePos = this.nodePositions[i];
      const dx: number = n.x - x;
      const dy: number = n.y - y;
      if (dx * dx + dy * dy <= (n.r + 4) * (n.r + 4)) {
        if (n.id > 0) {
          router.pushUrl({ url: `pages/SiteDetailPage?siteId=${n.id}` })
            .catch((error: BusinessError) => {
              hilog.error(0x0000, TAG, 'pushUrl failed: %{public}s', JSON.stringify(error));
            });
        }
        return;
      }
    }
  }

  build() {
    Canvas(this.ctx)
      .width('100%')
      .height(320)
      .onReady(() => {
        this.drawGraph();
      })
      .onClick((event: ClickEvent) => {
        this.onClickHit(event.x, event.y);
      })
  }
}
