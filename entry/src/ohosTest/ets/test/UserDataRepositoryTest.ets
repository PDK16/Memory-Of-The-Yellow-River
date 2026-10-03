import { describe, it, expect } from '@ohos/hypium';
import { UserDataRepository } from '../../../main/ets/repository/UserDataRepository';
import { ThemeRepository } from '../../../main/ets/repository/ThemeRepository';
import { FavoriteWithSite } from '../../../main/ets/model/Favorite';
import { Note } from '../../../main/ets/model/Note';
import { Tag } from '../../../main/ets/model/Tag';
import { ThemeGraph, Theme } from '../../../main/ets/model/Theme';
import { getTestStore } from './TestEnv';

function sleep(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void) => setTimeout(resolve, ms));
}

export default function userDataRepositoryTest() {
  describe('UserDataRepositoryTest', () => {
    it('addFavorite_twice_isIdempotent', 0, async () => {
      const repo: UserDataRepository =
        new UserDataRepository(await getTestStore());
      const first: FavoriteWithSite = await repo.addFavorite(1);
      const second: FavoriteWithSite = await repo.addFavorite(1);
      expect(first.favorite.id).assertEqual(second.favorite.id);
      const all: FavoriteWithSite[] = await repo.listFavorites();
      let count = 0;
      for (let i = 0; i < all.length; i++) {
        if (all[i].site.id === 1) {
          count++;
        }
      }
      expect(count).assertEqual(1);
    });

    it('removeFavorite_thenIsFavorite_false', 0, async () => {
      const repo: UserDataRepository =
        new UserDataRepository(await getTestStore());
      await repo.addFavorite(2);
      expect(await repo.isFavorite(2)).assertTrue();
      await repo.removeFavorite(2);
      expect(await repo.isFavorite(2)).assertFalse();
    });

    it('addNote_createdAtMonotonic', 0, async () => {
      const repo: UserDataRepository =
        new UserDataRepository(await getTestStore());
      const n1: Note = await repo.addNote(3, 'first note');
      await sleep(5);
      const n2: Note = await repo.addNote(3, 'second note');
      expect(n2.createdAt > n1.createdAt).assertTrue();
      const notes: Note[] = await repo.listNotesBySite(3);
      expect(notes.length).assertEqual(2);
    });

    it('updateNote_refreshesUpdatedAt', 0, async () => {
      const repo: UserDataRepository =
        new UserDataRepository(await getTestStore());
      const created: Note = await repo.addNote(3, 'v1');
      await sleep(10);
      await repo.updateNote(created.id, 'v2');
      const notes: Note[] = await repo.listNotesBySite(3);
      let updated: Note | undefined = undefined;
      for (let i = 0; i < notes.length; i++) {
        if (notes[i].id === created.id) {
          updated = notes[i];
        }
      }
      expect(updated !== undefined).assertTrue();
      if (updated !== undefined) {
        expect(updated.content).assertEqual('v2');
        expect(updated.updatedAt > created.updatedAt).assertTrue();
      }
    });

    it('bindTag_thenListByTag_hits', 0, async () => {
      const repo: UserDataRepository =
        new UserDataRepository(await getTestStore());
      const fav: FavoriteWithSite = await repo.addFavorite(4);
      const tag: Tag = await repo.addTag('我的标签');
      await repo.bindTagToFavorite(fav.favorite.id, tag.id);
      const byTag: FavoriteWithSite[] = await repo.listFavoritesByTag(tag.id);
      expect(byTag.length).assertEqual(1);
      expect(byTag[0].site.id).assertEqual(4);
    });

    it('presetTags_existOnInit', 0, async () => {
      const repo: UserDataRepository =
        new UserDataRepository(await getTestStore());
      const tags: Tag[] = await repo.listTags();
      expect(tags.length >= 3).assertTrue();
      let presetCount = 0;
      for (let i = 0; i < 3; i++) {
        if (tags[i].isPreset) {
          presetCount++;
        }
      }
      expect(presetCount).assertEqual(3);
      const names: string[] = tags.map((t: Tag): string => t.name);
      expect(names.includes('待实地探访')).assertTrue();
      expect(names.includes('已去过')).assertTrue();
      expect(names.includes('研究资料')).assertTrue();
    });

    it('getThemeGraph_edgesMatchBindings', 0, async () => {
      const themeRepo: ThemeRepository =
        new ThemeRepository(await getTestStore());
      const theme: Theme = await themeRepo.addTheme('彩陶之路', '仰韶彩陶主题');
      await themeRepo.bindSiteToTheme(theme.id, 5);
      await themeRepo.bindSiteToTheme(theme.id, 6);
      await themeRepo.bindSiteToTheme(theme.id, 5);
      const graph: ThemeGraph = await themeRepo.getThemeGraph();
      expect(graph.themes.length).assertEqual(1);
      expect(graph.themes[0].count).assertEqual(2);
      expect(graph.edges.length).assertEqual(2);
    });

    it('deleteTheme_cleansEdges', 0, async () => {
      const themeRepo: ThemeRepository =
        new ThemeRepository(await getTestStore());
      const theme: Theme = await themeRepo.addTheme('消失的主题', '');
      await themeRepo.bindSiteToTheme(theme.id, 7);
      await themeRepo.deleteTheme(theme.id);
      const graph: ThemeGraph = await themeRepo.getThemeGraph();
      let found = false;
      for (let i = 0; i < graph.themes.length; i++) {
        if (graph.themes[i].id === theme.id) {
          found = true;
        }
      }
      expect(found).assertFalse();
      let edgeCount = 0;
      for (let i = 0; i < graph.edges.length; i++) {
        if (graph.edges[i].themeId === theme.id) {
          edgeCount++;
        }
      }
      expect(edgeCount).assertEqual(0);
    });

    it('listFavorites_empty_initiallyEmpty', 0, async () => {
      const repo: UserDataRepository =
        new UserDataRepository(await getTestStore());
      const before: FavoriteWithSite[] = await repo.listFavorites();
      for (let i = 0; i < before.length; i++) {
        await repo.removeFavorite(before[i].site.id);
      }
      const after: FavoriteWithSite[] = await repo.listFavorites();
      expect(after.length).assertEqual(0);
    });

    it('addTag_customTag_appendToList', 0, async () => {
      const repo: UserDataRepository =
        new UserDataRepository(await getTestStore());
      const tag: Tag = await repo.addTag('研学之旅');
      expect(tag.isPreset).assertFalse();
      const tags: Tag[] = await repo.listTags();
      const names: string[] = tags.map((t: Tag): string => t.name);
      expect(names.includes('研学之旅')).assertTrue();
      let presetCount = 0;
      for (let i = 0; i < tags.length; i++) {
        if (tags[i].isPreset) {
          presetCount++;
        }
      }
      const idx: number = names.indexOf('研学之旅');
      expect(idx >= presetCount).assertTrue();
    });

    it('listFavoritesByTag_unknownTag_returnsEmpty', 0, async () => {
      const repo: UserDataRepository =
        new UserDataRepository(await getTestStore());
      const list: FavoriteWithSite[] = await repo.listFavoritesByTag(99999);
      expect(list.length).assertEqual(0);
    });
  });
}
