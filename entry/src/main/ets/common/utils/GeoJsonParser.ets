export interface GeoPoint {
  lng: number;
  lat: number;
}

interface GeoJsonRootRaw {
  type?: string;
  features?: GeoFeatureRaw[];
}

interface GeoFeatureRaw {
  type?: string;
  geometry?: GeoGeometryRaw;
}

interface GeoGeometryRaw {
  type?: string;
  coordinates?: Object;
}

interface GeoLineStringRaw {
  type?: string;
  coordinates?: Array<Array<number>>;
}

interface GeoMultiLineRaw {
  type?: string;
  coordinates?: Array<Array<Array<number>>>;
}

export class GeoJsonParser {
  static parse(raw: string): GeoPoint[][] {
    const lines: GeoPoint[][] = [];
    try {
      if (raw === undefined || raw === null) {
        return lines;
      }
      const trimmed: string = raw.trim();
      if (trimmed.length === 0) {
        return lines;
      }
      const root: GeoJsonRootRaw = JSON.parse(trimmed) as GeoJsonRootRaw;
      GeoJsonParser.collectFromRoot(root, lines);
      return lines;
    } catch (e) {
      return [];
    }
  }

  static isValidCoord(lng: number, lat: number): boolean {
    return Number.isFinite(lng) && Number.isFinite(lat) &&
      Math.abs(lng) <= 180 && Math.abs(lat) <= 90;
  }

  private static collectFromRoot(root: GeoJsonRootRaw, lines: GeoPoint[][]): void {
    const features: GeoFeatureRaw[] | undefined = root.features;
    if (features !== undefined && features !== null && features.length > 0) {
      for (let i = 0; i < features.length; i++) {
        const feature: GeoFeatureRaw = features[i];
        const geom: GeoGeometryRaw | undefined = feature.geometry;
        if (geom !== undefined && geom !== null) {
          GeoJsonParser.parseGeometry(geom, lines);
        }
      }
      return;
    }
    const rootType: string | undefined = root.type;
    if (rootType !== undefined && rootType !== null) {
      GeoJsonParser.parseGeometry(root as GeoGeometryRaw, lines);
    }
  }

  private static parseGeometry(geom: GeoGeometryRaw, lines: GeoPoint[][]): void {
    const geomType: string | undefined = geom.type;
    if (geomType === 'LineString') {
      const lineGeom: GeoLineStringRaw = geom as GeoLineStringRaw;
      const points: GeoPoint[] = GeoJsonParser.toPoints(lineGeom.coordinates);
      if (points.length > 0) {
        lines.push(points);
      }
    } else if (geomType === 'MultiLineString' || geomType === 'Polygon') {
      const multiGeom: GeoMultiLineRaw = geom as GeoMultiLineRaw;
      const multi: Array<Array<Array<number>>> | undefined = multiGeom.coordinates;
      if (multi === undefined || multi === null) {
        return;
      }
      for (let i = 0; i < multi.length; i++) {
        const points: GeoPoint[] = GeoJsonParser.toPoints(multi[i]);
        if (points.length > 0) {
          lines.push(points);
        }
      }
    }
  }

  private static toPoints(coords: Array<Array<number>> | undefined): GeoPoint[] {
    const points: GeoPoint[] = [];
    if (coords === undefined || coords === null) {
      return points;
    }
    for (let i = 0; i < coords.length; i++) {
      const pair: Array<number> = coords[i];
      if (pair === undefined || pair === null || pair.length < 2) {
        continue;
      }
      const lng: number = pair[0];
      const lat: number = pair[1];
      if (GeoJsonParser.isValidCoord(lng, lat)) {
        points.push({ lng: lng, lat: lat });
      }
    }
    return points;
  }
}
