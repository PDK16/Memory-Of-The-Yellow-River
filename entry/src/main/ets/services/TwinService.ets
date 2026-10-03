import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GeoJsonParser, GeoPoint } from '../common/utils/GeoJsonParser';

const TAG = 'TwinService';

export interface TwinMarker {
  siteId: number;
  name: string;
  era: string;
  lng: number;
  lat: number;
}

export interface FlyPoint {
  lng: number;
  lat: number;
  marker: TwinMarker | undefined;
}

export class TwinService {
  private riverPath: GeoPoint[][] = [];
  private markers: TwinMarker[] = [];
  private currentEra: string = '全部';
  private flying: boolean = false;
  private flyIndex: number = 0;

  static isValidCoord(lng: number, lat: number): boolean {
    return GeoJsonParser.isValidCoord(lng, lat);
  }

  async loadRiverPath(context: common.Context): Promise<void> {
    const raw: Uint8Array =
      context.resourceManager.getRawFileContentSync('geo/yellow_river.geojson');
    const text: string =
      util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(raw);
    this.riverPath = GeoJsonParser.parse(text);
    hilog.info(0x0000, TAG, 'riverPath lines=%{public}d',
      this.riverPath.length);
  }

  getRiverPath(): GeoPoint[][] {
    return this.riverPath;
  }

  addSiteMarker(siteId: number, name: string, era: string,
    lng: number, lat: number): void {
    if (!TwinService.isValidCoord(lng, lat)) {
      hilog.warn(0x0000, TAG, 'skip invalid marker coords lng=%{public}f lat=%{public}f',
        lng, lat);
      return;
    }
    this.markers.push({ siteId: siteId, name: name, era: era, lng: lng, lat: lat });
  }

  markerCount(): number {
    return this.markers.length;
  }

  getVisibleMarkers(): TwinMarker[] {
    const visible: TwinMarker[] = [];
    for (let i = 0; i < this.markers.length; i++) {
      if (this.currentEra === '全部' || this.markers[i].era === this.currentEra) {
        visible.push(this.markers[i]);
      }
    }
    return visible;
  }

  setTimeEra(era: string): void {
    this.currentEra = era;
  }

  getCurrentEra(): string {
    return this.currentEra;
  }

  buildFlyPath(): FlyPoint[] {
    const path: FlyPoint[] = [];
    for (let i = 0; i < this.riverPath.length; i++) {
      const line: GeoPoint[] = this.riverPath[i];
      for (let j = 0; j < line.length; j++) {
        path.push({ lng: line[j].lng, lat: line[j].lat, marker: undefined });
      }
    }
    const visible: TwinMarker[] = this.getVisibleMarkers();
    for (let i = 0; i < visible.length; i++) {
      path.push({ lng: visible[i].lng, lat: visible[i].lat, marker: visible[i] });
    }
    return path;
  }

  startFlyOver(): void {
    this.flying = true;
    this.flyIndex = 0;
  }

  stopFlyOver(): void {
    this.flying = false;
  }

  isFlying(): boolean {
    return this.flying;
  }

  getFlyIndex(): number {
    return this.flyIndex;
  }

  advanceFly(): FlyPoint | undefined {
    if (!this.flying) {
      return undefined;
    }
    const path: FlyPoint[] = this.buildFlyPath();
    if (this.flyIndex >= path.length) {
      this.flyIndex = 0;
    }
    this.flyIndex++;
    return path[this.flyIndex - 1];
  }
}
