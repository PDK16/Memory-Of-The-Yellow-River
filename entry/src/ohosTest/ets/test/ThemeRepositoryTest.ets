import { describe, it, expect } from '@ohos/hypium';
import { ThemeRepository } from '../../../main/ets/repository/ThemeRepository';
import { getTestStore } from './TestEnv';

export default function themeRepositoryTest() {
  describe('ThemeRepositoryTest', () => {
    it('getThemeGraph_countEqualsBindings', 0, async () => {
      const store = await getTestStore();
      const repo: ThemeRepository = new ThemeRepository(store);
      const theme = await repo.addTheme('图谱测试主题_' + Date.now().toString(), '');
      await repo.bindSiteToTheme(theme.id, 1);
      await repo.bindSiteToTheme(theme.id, 2);
      await repo.bindSiteToTheme(theme.id, 1);

      const graph = await repo.getThemeGraph();
      let count = -1;
      for (let i = 0; i < graph.themes.length; i++) {
        if (graph.themes[i].id === theme.id) {
          count = graph.themes[i].count;
        }
      }
      expect(count).assertEqual(2);

      let edgeCount = 0;
      for (let i = 0; i < graph.edges.length; i++) {
        if (graph.edges[i].themeId === theme.id) {
          edgeCount++;
        }
      }
      expect(edgeCount).assertEqual(2);

      await repo.deleteTheme(theme.id);
    });
  });
}
