import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper } from '../repository/DbHelper';
import { UserDataRepository } from '../repository/UserDataRepository';
import { FavoriteWithSite } from '../model/Favorite';
import { Tag } from '../model/Tag';
import { formatTime } from '../common/utils/TimeUtil';
import {
  COLOR_PRIMARY,
  COLOR_SELECTED,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED,
  eraColor
} from '../common/constants/Constants';

const TAG = 'CollectionPage';

interface CollectionItem {
  favorite: FavoriteWithSite;
  boundTagIds: number[];
  dateText: string;
}

@Entry
@Component
struct CollectionPage {
  @State items: CollectionItem[] = [];
  @State tags: Tag[] = [];
  @State selectedTagId: number = 0;
  @State newTagName: string = '';
  @State loading: boolean = true;

  aboutToAppear(): void {
    this.refreshAll();
  }

  async refreshAll(): Promise<void> {
    await this.refreshTags();
    await this.refreshList();
    this.loading = false;
  }

  async refreshTags(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      this.tags = await userRepo.listTags();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'refreshTags failed: %{public}s', JSON.stringify(err));
    }
  }

  async refreshList(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      const favorites: FavoriteWithSite[] = this.selectedTagId === 0
        ? await userRepo.listFavorites()
        : await userRepo.listFavoritesByTag(this.selectedTagId);
      const items: CollectionItem[] = [];
      for (let i = 0; i < favorites.length; i++) {
        const favTags: Tag[] = await userRepo.listTagsByFavorite(favorites[i].favorite.id);
        const ids: number[] = [];
        for (let j = 0; j < favTags.length; j++) {
          ids.push(favTags[j].id);
        }
        items.push({
          favorite: favorites[i],
          boundTagIds: ids,
          dateText: formatTime(favorites[i].favorite.createdAt)
        });
      }
      this.items = items;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'refreshList failed: %{public}s', JSON.stringify(err));
      this.items = [];
    }
  }

  async addNewTag(): Promise<void> {
    const name: string = this.newTagName.trim();
    if (name === '') {
      return;
    }
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      await userRepo.addTag(name);
      this.newTagName = '';
      await this.refreshTags();
      await this.refreshList();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'addNewTag failed: %{public}s', JSON.stringify(err));
    }
  }

  async toggleTagForItem(favoriteId: number, tagId: number): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      const bound: Tag[] = await userRepo.listTagsByFavorite(favoriteId);
      let has = false;
      for (let i = 0; i < bound.length; i++) {
        if (bound[i].id === tagId) {
          has = true;
        }
      }
      if (has) {
        await userRepo.unbindTagFromFavorite(favoriteId, tagId);
      } else {
        await userRepo.bindTagToFavorite(favoriteId, tagId);
      }
      await this.refreshList();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'toggleTagForItem failed: %{public}s', JSON.stringify(err));
    }
  }

  build() {
    Column() {
      Row() {
        Text('←')
          .fontSize(22)
          .fontColor('#111827')
          .onClick(() => {
            router.back();
          })
        Text('我的收藏')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
        Text('备份')
          .fontSize(14)
          .fontColor(COLOR_PRIMARY)
          .padding({ left: 12, top: 6, bottom: 6 })
          .onClick(() => {
            router.pushUrl({ url: 'pages/BackupPage' })
              .catch((error: BusinessError) => {
                hilog.error(0x0000, TAG, 'pushUrl failed: %{public}s', JSON.stringify(error));
              });
          })
      }
      .width('100%')

      Flex({ wrap: FlexWrap.Wrap }) {
        Text('全部')
          .fontSize(13)
          .fontColor(this.selectedTagId === 0 ? COLOR_PRIMARY : COLOR_TEXT_SECONDARY)
          .backgroundColor(this.selectedTagId === 0 ? COLOR_SELECTED : COLOR_UNSELECTED)
          .borderRadius(14)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .margin({ right: 8, bottom: 8 })
          .onClick(() => {
            this.selectedTagId = 0;
            this.refreshList();
          })
        ForEach(this.tags, (tag: Tag) => {
          Text(tag.name)
            .fontSize(13)
            .fontColor(this.selectedTagId === tag.id ? COLOR_PRIMARY : COLOR_TEXT_SECONDARY)
            .backgroundColor(this.selectedTagId === tag.id ? COLOR_SELECTED : COLOR_UNSELECTED)
            .borderRadius(14)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .margin({ right: 8, bottom: 8 })
            .onClick(() => {
              this.selectedTagId = tag.id;
              this.refreshList();
            })
        }, (tag: Tag) => tag.id.toString() + (this.selectedTagId === tag.id ? '_on' : '_off'))
      }
      .width('100%')
      .margin({ top: 14 })

      Row({ space: 10 }) {
        TextInput({ placeholder: '新建标签，如「研学之旅」', text: this.newTagName })
          .layoutWeight(1)
          .height(38)
          .fontSize(13)
          .backgroundColor(COLOR_UNSELECTED)
          .borderRadius(8)
          .onChange((value: string): void => {
            this.newTagName = value;
          })
        Text('添加')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_PRIMARY)
          .onClick(() => {
            this.addNewTag();
          })
      }
      .width('100%')
      .margin({ top: 6 })

      if (this.items.length === 0) {
        Column({ space: 8 }) {
          Text(this.loading ? '加载中…' : '暂无收藏')
            .fontSize(15)
            .fontColor(COLOR_TEXT_SECONDARY)
          if (!this.loading) {
            Text(this.selectedTagId === 0 ? '去检索页发现感兴趣的遗址吧' : '该标签下暂无收藏')
              .fontSize(12)
              .fontColor(COLOR_TEXT_TERTIARY)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 10 }) {
          ForEach(this.items, (item: CollectionItem) => {
            ListItem() {
              this.itemCard(item)
            }
          }, (item: CollectionItem) => item.favorite.favorite.id.toString())
        }
        .width('100%')
        .layoutWeight(1)
        .margin({ top: 10 })
        .scrollBar(BarState.Off)
      }
    }
    .padding(16)
    .width('100%')
    .height('100%')
  }

  @Builder
  itemCard(item: CollectionItem) {
    Column({ space: 6 }) {
      Row() {
        Text(item.favorite.site.era)
          .fontSize(11)
          .fontColor('#FFFFFF')
          .backgroundColor(eraColor(item.favorite.site.era))
          .borderRadius(4)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        Text(item.favorite.site.name)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 8 })
          .layoutWeight(1)
      }
      .width('100%')

      Text(`${item.favorite.site.city} · ${item.favorite.site.type} · 收藏于 ${item.dateText}`)
        .fontSize(12)
        .fontColor(COLOR_TEXT_SECONDARY)

      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.tags, (tag: Tag) => {
          Text(tag.name)
            .fontSize(12)
            .fontColor(item.boundTagIds.includes(tag.id) ? COLOR_PRIMARY : COLOR_TEXT_TERTIARY)
            .backgroundColor(item.boundTagIds.includes(tag.id) ? COLOR_SELECTED : COLOR_UNSELECTED)
            .borderRadius(12)
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .margin({ right: 6, bottom: 6 })
            .onClick(() => {
              this.toggleTagForItem(item.favorite.favorite.id, tag.id);
            })
        }, (tag: Tag) => item.favorite.favorite.id.toString() + '_' + tag.id.toString() +
          (item.boundTagIds.includes(tag.id) ? '_on' : '_off'))
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(12)
    .backgroundColor('#F9FAFB')
    .width('100%')
    .onClick(() => {
      router.pushUrl({ url: `pages/SiteDetailPage?siteId=${item.favorite.site.id}` })
        .catch((error: BusinessError) => {
          hilog.error(0x0000, TAG, 'pushUrl failed: %{public}s', JSON.stringify(error));
        });
    })
  }
}
