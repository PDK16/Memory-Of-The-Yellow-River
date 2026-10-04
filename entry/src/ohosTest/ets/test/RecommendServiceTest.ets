import { describe, it, expect } from '@ohos/hypium';
import { RecommendService } from '../../../main/ets/services/RecommendService';
import { Site } from '../../../main/ets/model/Site';
import { getTestStore } from './TestEnv';

function getSvc(): Promise<RecommendService> {
  return getTestStore().then((store) => new RecommendService(store));
}

export default function recommendServiceTest() {
  describe('RecommendServiceTest', () => {
    it('getRecommendations_noBehavior_returnsDiverseEras', 0, async () => {
      const svc: RecommendService = await getSvc();
      const list: Site[] = await svc.getRecommendations(5);
      expect(list.length).assertEqual(5);
      const eras: string[] = [];
      for (let i = 0; i < list.length; i++) {
        if (!eras.includes(list[i].era)) {
          eras.push(list[i].era);
        }
      }
      expect(eras.length).assertEqual(list.length);
    });

    it('recordAction_unknownSite_doesNotThrow', 0, async () => {
      const svc: RecommendService = await getSvc();
      await svc.recordAction(99999, 'view');
      const list: Site[] = await svc.getRecommendations(5);
      expect(list.length >= 0).assertTrue();
    });

    it('recordAction_thenTopK_diverseEras', 0, async () => {
      const svc: RecommendService = await getSvc();
      await svc.recordAction(1, 'view');
      const list: Site[] = await svc.getRecommendations(3);
      expect(list.length).assertEqual(3);
      for (let i = 0; i < list.length; i++) {
        expect(list[i].id !== 1).assertTrue();
      }
      expect(list[0].era).assertEqual('仰韶');
      const eras: string[] = [];
      for (let i = 0; i < list.length; i++) {
        if (!eras.includes(list[i].era)) {
          eras.push(list[i].era);
        }
      }
      expect(eras.length).assertEqual(list.length);
    });

    it('recordAction_favorite_greaterWeight', 0, async () => {
      const svc: RecommendService = await getSvc();
      await svc.recordAction(12, 'view');
      await svc.recordAction(26, 'favorite');
      const feature = await svc.buildUserFeature();
      expect(feature.era).assertEqual('宋');
      expect(feature.city).assertEqual('开封');
      const list: Site[] = await svc.getRecommendations(5);
      expect(list.length >= 1).assertTrue();
      expect(list[0].era).assertEqual('宋');
      expect(list[0].city).assertEqual('开封');
    });
  });
}
