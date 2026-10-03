import { describe, it, expect } from '@ohos/hypium';
import { TwinService } from '../../../main/ets/services/TwinService';
import { getTestContext } from './TestEnv';

export default function twinServiceTest() {
  describe('TwinServiceTest', () => {
    it('addSiteMarker_outOfRangeCoords_skipped', 0, () => {
      const svc: TwinService = new TwinService();
      svc.addSiteMarker(1, '越界遗址', '仰韶', 200, 91);
      expect(svc.markerCount()).assertEqual(0);
    });

    it('addSiteMarker_validCoords_added', 0, () => {
      const svc: TwinService = new TwinService();
      svc.addSiteMarker(1, '仰韶村遗址', '仰韶', 111.85, 34.75);
      expect(svc.markerCount()).assertEqual(1);
      const visible = svc.getVisibleMarkers();
      expect(visible.length).assertEqual(1);
      expect(visible[0].name).assertEqual('仰韶村遗址');
    });

    it('setTimeEra_filtersVisibleMarkers', 0, () => {
      const svc: TwinService = new TwinService();
      svc.addSiteMarker(1, '仰韶村遗址', '仰韶', 111.85, 34.75);
      svc.addSiteMarker(2, '州桥遗址', '宋', 114.35, 34.80);
      expect(svc.getVisibleMarkers().length).assertEqual(2);

      svc.setTimeEra('宋');
      const songOnly = svc.getVisibleMarkers();
      expect(songOnly.length).assertEqual(1);
      expect(songOnly[0].era).assertEqual('宋');

      svc.setTimeEra('全部');
      expect(svc.getVisibleMarkers().length).assertEqual(2);
    });

    it('buildFlyPath_includesMarkers', 0, async () => {
      const svc: TwinService = new TwinService();
      await svc.loadRiverPath(await getTestContext());
      expect(svc.getRiverPath().length > 0).assertTrue();

      svc.addSiteMarker(1, '仰韶村遗址', '仰韶', 111.85, 34.75);
      const path = svc.buildFlyPath();
      expect(path.length > 1).assertTrue();
      let stops = 0;
      for (let i = 0; i < path.length; i++) {
        if (path[i].marker !== undefined) {
          stops++;
        }
      }
      expect(stops).assertEqual(1);
    });
  });
}
