import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper } from '../repository/DbHelper';
import { UserDataRepository } from '../repository/UserDataRepository';
import { FavoriteWithSite } from '../model/Favorite';
import { Tag } from '../model/Tag';
import { CloudSyncService } from '../services/CloudSyncService';
import { formatTime } from '../common/utils/TimeUtil';
import { RouteUtil } from '../common/utils/RouteUtil';
import {
  COLOR_DANGER,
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
  // 为标签选择遗址（新建标签后的下一步，或从标签管理进入）
  @State pickingTagId: number = 0;
  @State pickingTagName: string = '';
  @State pickingFavorites: FavoriteWithSite[] = [];
  @State pickingSelectedFavIds: number[] = [];
  // 标签管理（长按标签：重命名 / 删除 / 选择遗址）
  @State editingTagId: number = 0;
  @State editingTagName: string = '';
  @State renameInput: string = '';

  aboutToAppear(): void {
    this.refreshAll();
    this.syncFromCloud();
  }

  /** 已登录时与云端同步：云端有数据则拉取覆盖本地；云端为空则把本地上传（首次同步）。 */
  private async syncFromCloud(): Promise<void> {
    const result = await CloudSyncService.pullFavorites(getContext(this));
    if (result === 'applied') {
      await this.refreshAll();
      this.toast('已从云端同步收藏');
    } else if (result === 'cloudEmpty') {
      CloudSyncService.pushFavorites(getContext(this));
    }
  }

  /** 本地收藏/标签发生变化后推送到云端（已登录时）。 */
  private pushToCloud(): void {
    CloudSyncService.pushFavorites(getContext(this));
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
      const tag: Tag = await userRepo.addTag(name);
      this.newTagName = '';
      await this.refreshTags();
      this.pushToCloud();
      // 创建成功后进入“选择遗址”下一步
      await this.startPickingForTag(tag.id, tag.name);
      this.toast(`标签「${tag.name}」已创建，请选择要加入的遗址`);
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'addNewTag failed: %{public}s', JSON.stringify(err));
    }
  }

  private async startPickingForTag(tagId: number, tagName: string): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      this.exitEditing();
      this.pickingTagId = tagId;
      this.pickingTagName = tagName;
      this.pickingFavorites = await userRepo.listFavorites();
      const bound: FavoriteWithSite[] = await userRepo.listFavoritesByTag(tagId);
      const ids: number[] = [];
      for (let i = 0; i < bound.length; i++) {
        ids.push(bound[i].favorite.id);
      }
      this.pickingSelectedFavIds = ids;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'startPickingForTag failed: %{public}s', JSON.stringify(err));
    }
  }

  private exitPicking(): void {
    this.pickingTagId = 0;
    this.pickingTagName = '';
    this.pickingFavorites = [];
    this.pickingSelectedFavIds = [];
  }

  togglePickingFavorite(favoriteId: number): void {
    const idx: number = this.pickingSelectedFavIds.indexOf(favoriteId);
    if (idx >= 0) {
      this.pickingSelectedFavIds.splice(idx, 1);
    } else {
      this.pickingSelectedFavIds.push(favoriteId);
    }
  }

  async confirmPicking(): Promise<void> {
    const tagId: number = this.pickingTagId;
    const tagName: string = this.pickingTagName;
    const selected: number[] = this.pickingSelectedFavIds;
    if (tagId > 0) {
      try {
        const store = await DbHelper.getRdbStore(getContext(this));
        const userRepo: UserDataRepository = new UserDataRepository(store);
        const bound: FavoriteWithSite[] = await userRepo.listFavoritesByTag(tagId);
        for (let i = 0; i < bound.length; i++) {
          const fid: number = bound[i].favorite.id;
          if (selected.indexOf(fid) < 0) {
            await userRepo.unbindTagFromFavorite(fid, tagId);
          }
        }
        for (let i = 0; i < selected.length; i++) {
          await userRepo.bindTagToFavorite(selected[i], tagId);
        }
      } catch (error) {
        const err = error as BusinessError;
        hilog.error(0x0000, TAG, 'confirmPicking failed: %{public}s', JSON.stringify(err));
      }
    }
    this.exitPicking();
    this.selectedTagId = tagId;
    await this.refreshList();
    this.pushToCloud();
    this.toast(`「${tagName}」已更新，共 ${selected.length} 处遗址`);
  }

  async skipPicking(): Promise<void> {
    const tagId: number = this.pickingTagId;
    this.exitPicking();
    this.selectedTagId = tagId;
    await this.refreshList();
  }

  private startEditTag(tag: Tag): void {
    this.exitPicking();
    this.editingTagId = tag.id;
    this.editingTagName = tag.name;
    this.renameInput = tag.name;
  }

  private exitEditing(): void {
    this.editingTagId = 0;
    this.editingTagName = '';
    this.renameInput = '';
  }

  async confirmRenameTag(): Promise<void> {
    const name: string = this.renameInput.trim();
    if (name === '') {
      this.toast('标签名不能为空');
      return;
    }
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      await userRepo.renameTag(this.editingTagId, name);
      this.exitEditing();
      await this.refreshTags();
      await this.refreshList();
      this.pushToCloud();
      this.toast('标签已重命名');
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'renameTag failed: %{public}s', JSON.stringify(err));
      this.toast('重命名失败：名称可能已被占用');
    }
  }

  async confirmDeleteTag(): Promise<void> {
    const tagId: number = this.editingTagId;
    const tagName: string = this.editingTagName;
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      await userRepo.deleteTag(tagId);
      this.exitEditing();
      if (this.selectedTagId === tagId) {
        this.selectedTagId = 0;
      }
      await this.refreshTags();
      await this.refreshList();
      this.pushToCloud();
      this.toast(`标签「${tagName}」已删除`);
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'deleteTag failed: %{public}s', JSON.stringify(err));
      this.toast('删除失败，请重试');
    }
  }

  private enterPickingFromEditing(): void {
    const tagId: number = this.editingTagId;
    const tagName: string = this.editingTagName;
    this.exitEditing();
    this.startPickingForTag(tagId, tagName);
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2500 });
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
      this.pushToCloud();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'toggleTagForItem failed: %{public}s', JSON.stringify(err));
    }
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .fontSize(14)
          .backgroundColor(COLOR_UNSELECTED)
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
            .gesture(
              LongPressGesture()
                .onAction(() => {
                  this.startEditTag(tag);
                })
            )
        }, (tag: Tag) => tag.id.toString() + (this.selectedTagId === tag.id ? '_on' : '_off'))
      }
      .width('100%')
      .margin({ top: 14 })

      Text('长按标签可重命名或删除')
        .fontSize(11)
        .fontColor(COLOR_TEXT_TERTIARY)
        .width('100%')

      if (this.pickingTagId > 0) {
        this.pickingPanel()
      } else if (this.editingTagId > 0) {
        this.editingPanel()
      } else {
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
      }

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
  pickingPanel() {
    Column({ space: 10 }) {
      Text(`为标签「${this.pickingTagName}」选择要加入的遗址`)
        .fontSize(13)
        .fontColor(COLOR_TEXT_SECONDARY)
        .width('100%')
      if (this.pickingFavorites.length === 0) {
        Text('暂无收藏的遗址，可先去收藏遗址后再来绑定')
          .fontSize(12)
          .fontColor(COLOR_TEXT_TERTIARY)
          .width('100%')
      } else {
        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.pickingFavorites, (fav: FavoriteWithSite) => {
              Row({ space: 8 }) {
                Text(fav.site.era)
                  .fontSize(11)
                  .fontColor('#FFFFFF')
                  .backgroundColor(eraColor(fav.site.era))
                  .borderRadius(4)
                  .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                Text(fav.site.name)
                  .fontSize(14)
                  .fontColor('#111827')
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(this.pickingSelectedFavIds.includes(fav.favorite.id) ? '✓' : '')
                  .fontSize(16)
                  .fontColor(COLOR_PRIMARY)
                  .width(24)
                  .textAlign(TextAlign.End)
              }
              .width('100%')
              .padding({ left: 10, right: 10, top: 8, bottom: 8 })
              .borderRadius(8)
              .backgroundColor(this.pickingSelectedFavIds.includes(fav.favorite.id)
                ? COLOR_SELECTED : COLOR_UNSELECTED)
              .onClick(() => {
                this.togglePickingFavorite(fav.favorite.id);
              })
            }, (fav: FavoriteWithSite) => fav.favorite.id.toString() +
              (this.pickingSelectedFavIds.includes(fav.favorite.id) ? '_on' : '_off'))
          }
          .width('100%')
        }
        .width('100%')
        .constraintSize({ maxHeight: 260 })
        .scrollBar(BarState.Off)
      }
      Row({ space: 10 }) {
        Button('跳过')
          .fontSize(14)
          .height(38)
          .layoutWeight(1)
          .backgroundColor(COLOR_UNSELECTED)
          .fontColor(COLOR_TEXT_SECONDARY)
          .onClick(() => {
            this.skipPicking();
          })
        Button(this.pickingSelectedFavIds.length > 0 ?
          `完成（已选 ${this.pickingSelectedFavIds.length} 处）` : '完成')
          .fontSize(14)
          .height(38)
          .layoutWeight(1)
          .backgroundColor(COLOR_PRIMARY)
          .onClick(() => {
            this.confirmPicking();
          })
      }
      .width('100%')
    }
    .width('100%')
    .margin({ top: 6 })
    .padding(12)
    .borderRadius(12)
    .backgroundColor('#F9FAFB')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  editingPanel() {
    Column({ space: 10 }) {
      Text(`管理标签「${this.editingTagName}」`)
        .fontSize(13)
        .fontColor(COLOR_TEXT_SECONDARY)
        .width('100%')
      TextInput({ placeholder: '新的标签名', text: this.renameInput })
        .width('100%')
        .height(40)
        .fontSize(13)
        .backgroundColor(COLOR_UNSELECTED)
        .borderRadius(8)
        .onChange((value: string): void => {
          this.renameInput = value;
        })
      Row({ space: 10 }) {
        Button('删除标签')
          .fontSize(14)
          .height(38)
          .layoutWeight(1)
          .backgroundColor(COLOR_UNSELECTED)
          .fontColor(COLOR_DANGER)
          .onClick(() => {
            this.confirmDeleteTag();
          })
        Button('保存重命名')
          .fontSize(14)
          .height(38)
          .layoutWeight(1)
          .backgroundColor(COLOR_PRIMARY)
          .onClick(() => {
            this.confirmRenameTag();
          })
      }
      .width('100%')
      Text('管理标签内的遗址 →')
        .fontSize(13)
        .fontColor(COLOR_PRIMARY)
        .width('100%')
        .onClick(() => {
          this.enterPickingFromEditing();
        })
      Text('取消')
        .fontSize(13)
        .fontColor(COLOR_TEXT_TERTIARY)
        .width('100%')
        .textAlign(TextAlign.Center)
        .onClick(() => {
          this.exitEditing();
        })
    }
    .width('100%')
    .margin({ top: 6 })
    .padding(12)
    .borderRadius(12)
    .backgroundColor('#F9FAFB')
    .alignItems(HorizontalAlign.Start)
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
      RouteUtil.goSiteDetail(item.favorite.site.id);
    })
  }
}
