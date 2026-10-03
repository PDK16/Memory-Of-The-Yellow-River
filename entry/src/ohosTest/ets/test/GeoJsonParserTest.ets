import { describe, beforeAll, it, expect } from '@ohos/hypium';
import { GeoJsonParser, GeoPoint } from '../../../main/ets/common/utils/GeoJsonParser';

export default function geoJsonParserTest() {
  describe('GeoJsonParserTest', () => {
    beforeAll(() => {
    });
    it('parse_invalidJson_returnsEmpty', 0, () => {
      const lines: GeoPoint[][] = GeoJsonParser.parse('{ this is not valid json');
      expect(lines.length).assertEqual(0);
    });
    it('parse_emptyInput_returnsEmpty', 0, () => {
      const lines: GeoPoint[][] = GeoJsonParser.parse('');
      expect(lines.length).assertEqual(0);
    });
    it('parse_validLineString_extractsPoints', 0, () => {
      const raw: string = '{"type":"FeatureCollection","features":[' +
        '{"type":"Feature","properties":{},"geometry":{"type":"LineString",' +
        '"coordinates":[[110.0,34.0],[111.0,35.0],[112.0,36.0]]}}]}';
      const lines: GeoPoint[][] = GeoJsonParser.parse(raw);
      expect(lines.length).assertEqual(1);
      expect(lines[0].length).assertEqual(3);
      expect(lines[0][0].lng).assertEqual(110.0);
      expect(lines[0][0].lat).assertEqual(34.0);
      expect(lines[0][2].lng).assertEqual(112.0);
    });
    it('parse_outOfRangeCoords_skipped', 0, () => {
      const raw: string = '{"type":"FeatureCollection","features":[' +
        '{"type":"Feature","properties":{},"geometry":{"type":"LineString",' +
        '"coordinates":[[200.0,91.0],[112.5,34.6]]}}]}';
      const lines: GeoPoint[][] = GeoJsonParser.parse(raw);
      expect(lines.length).assertEqual(1);
      expect(lines[0].length).assertEqual(1);
      expect(lines[0][0].lng).assertEqual(112.5);
    });
    it('parse_multiLineString_extractsLines', 0, () => {
      const raw: string = '{"type":"FeatureCollection","features":[' +
        '{"type":"Feature","properties":{},"geometry":{"type":"MultiLineString",' +
        '"coordinates":[[[110.0,34.0],[111.0,35.0]],[[112.0,36.0],[113.0,37.0]]]}}]}';
      const lines: GeoPoint[][] = GeoJsonParser.parse(raw);
      expect(lines.length).assertEqual(2);
      expect(lines[0].length).assertEqual(2);
      expect(lines[1].length).assertEqual(2);
    });
  });
}
