import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper, SyncHolder } from '../repository/DbHelper';
import { SiteRepository } from '../repository/SiteRepository';
import { UserDataRepository } from '../repository/UserDataRepository';
import { RecommendService } from '../services/RecommendService';
import { SyncService } from '../services/SyncService';
import { CloudSyncService } from '../services/CloudSyncService';
import { NavigationService, NavResult } from '../services/NavigationService';
import { Site, PoemEntry } from '../model/Site';
import { Note } from '../model/Note';
import { Tag } from '../model/Tag';
import { FavoriteWithSite } from '../model/Favorite';
import { CollapseSection } from '../components/CollapseSection';
import { RouteUtil } from '../common/utils/RouteUtil';
import { formatTime } from '../common/utils/TimeUtil';
import {
  COLOR_DANGER,
  COLOR_FAVORITE,
  COLOR_PRIMARY,
  COLOR_SELECTED,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED,
  eraColor
} from '../common/constants/Constants';

const TAG = 'SiteDetailPage';

function parseSiteIdFromParams(params: Object | undefined): number {
  if (params === undefined || params === null) {
    return -1;
  }
  const record: Record<string, Object> = params as Record<string, Object>;
  const raw: Object | undefined = record['siteId'];
  if (typeof raw === 'string') {
    const n: number = Number(raw);
    return Number.isNaN(n) ? -1 : n;
  }
  if (typeof raw === 'number') {
    return raw;
  }
  return -1;
}

@Entry
@Component
struct SiteDetailPage {
  @State siteId: number = -1;
  @State site: Site | undefined = undefined;
  @State loaded: boolean = false;
  @State isFav: boolean = false;
  @State favId: number = -1;
  @State notes: Note[] = [];
  @State tags: Tag[] = [];
  @State boundTagIds: number[] = [];
  @State noteInput: string = '';
  @State expIntro: boolean = true;
  @State expArch: boolean = false;
  @State expEvents: boolean = false;
  @State expPoems: boolean = false;
  @State expTourism: boolean = false;
  @State expNotes: boolean = true;
  @State expTags: boolean = true;
  @State imageFiles: string[] = [];
  @State ossImages: string[] = [];

  aboutToAppear(): void {
    this.siteId = parseSiteIdFromParams(router.getParams());
    if (this.siteId <= 0) {
      this.loaded = true;
      return;
    }
    this.loadSiteImages();
    this.initAll();
    this.subscribeNoteChanges();
  }

  isImageFile(name: string): boolean {
    return name.endsWith('.jpg') || name.endsWith('.jpeg') || name.endsWith('.png') || name.endsWith('.webp');
  }

  firstPoemLine(): string {
    if (this.site === undefined || this.site.poemList.length === 0) {
      return '';
    }
    const body: string = this.site.poemList[0].body;
    const lines: string[] = body.split('\n');
    return lines.length > 0 ? lines[0] : '';
  }

  loadSiteImages(): void {
    try {
      getContext(this).resourceManager.getRawFileList('site_images/', (error: BusinessError, value: Array<string>) => {
        if (error !== null && error !== undefined) {
          hilog.error(0x0000, TAG, 'getRawFileList failed: %{public}s', JSON.stringify(error));
          return;
        }
        const files: string[] = [];
        const prefix: string = `${this.siteId}_`;
        for (let i = 0; i < value.length; i++) {
          const entry: string = value[i];
          const slash: number = entry.lastIndexOf('/');
          const name: string = slash >= 0 ? entry.substring(slash + 1) : entry;
          if (name.startsWith(prefix) && this.isImageFile(name)) {
            files.push('site_images/' + name);
          }
        }
        files.sort((a: string, b: string): number => a.localeCompare(b));
        this.imageFiles = files;
      });
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'loadSiteImages failed: %{public}s', JSON.stringify(err));
    }
  }

  subscribeNoteChanges(): void {
    SyncHolder.get(getContext(this))
      .then((svc: SyncService) => {
        svc.onNoteChanged((): void => {
          this.onRemoteNoteChanged();
        });
      })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'subscribeNoteChanges failed: %{public}s', JSON.stringify(error));
      });
  }

  async onRemoteNoteChanged(): Promise<void> {
    await this.refreshUserData();
    this.getUIContext().getPromptAction()
      .showToast({ message: '笔记已更新为最新版本', duration: 2000 });
  }

  async initAll(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const siteRepo: SiteRepository = new SiteRepository(store);
      const recSvc: RecommendService = new RecommendService(store);
      this.site = await siteRepo.getSiteById(this.siteId);
      this.loaded = true;
      if (this.site === undefined) {
        return;
      }
      const remoteUrls: string[] = [];
      for (const url of this.site.images) {
        if (url.startsWith('https://')) {
          remoteUrls.push(url);
        }
      }
      this.ossImages = remoteUrls;
      await recSvc.recordAction(this.siteId, 'view');
      await this.refreshUserData();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'initAll failed: %{public}s', JSON.stringify(err));
      this.loaded = true;
    }
  }

  async refreshUserData(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      const fav: FavoriteWithSite | undefined = await userRepo.getFavoriteBySite(this.siteId);
      this.isFav = fav !== undefined;
      this.favId = fav === undefined ? -1 : fav.favorite.id;
      this.notes = await userRepo.listNotesBySite(this.siteId);
      this.tags = await userRepo.listTags();
      const bound: Tag[] = this.favId > 0 ? await userRepo.listTagsByFavorite(this.favId) : [];
      const ids: number[] = [];
      for (let i = 0; i < bound.length; i++) {
        ids.push(bound[i].id);
      }
      this.boundTagIds = ids;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'refreshUserData failed: %{public}s', JSON.stringify(err));
    }
  }

  async toggleFavorite(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      const recSvc: RecommendService = new RecommendService(store);
      if (this.isFav) {
        await userRepo.removeFavorite(this.siteId);
        this.isFav = false;
        this.favId = -1;
        this.boundTagIds = [];
      } else {
        const fav: FavoriteWithSite = await userRepo.addFavorite(this.siteId);
        this.isFav = true;
        this.favId = fav.favorite.id;
        await recSvc.recordAction(this.siteId, 'favorite');
      }
      CloudSyncService.pushFavorites(getContext(this));
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'toggleFavorite failed: %{public}s', JSON.stringify(err));
    }
  }

  async startNavigation(): Promise<void> {
    if (this.site === undefined) {
      return;
    }
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    const result: NavResult = await NavigationService.startNavigation(
      context, this.site.name, this.site.lng, this.site.lat);
    this.getUIContext().getPromptAction().showToast({
      message: result === 'opened'
        ? `正在打开百度地图，导航到${this.site.name}…`
        : '未检测到百度地图 App，导航功能将在接入后开放',
      duration: 2000
    });
  }

  async saveNote(): Promise<void> {
    const content: string = this.noteInput.trim();
    if (content === '') {
      return;
    }
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      await userRepo.addNote(this.siteId, content);
      this.noteInput = '';
      this.notes = await userRepo.listNotesBySite(this.siteId);
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'saveNote failed: %{public}s', JSON.stringify(err));
    }
  }

  confirmDeleteNote(noteId: number): void {
    AlertDialog.show({
      title: '删除笔记',
      message: '删除后不可恢复，确定删除这条笔记吗？',
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: COLOR_DANGER,
        action: (): void => {
          this.deleteNote(noteId);
        }
      }
    });
  }

  async deleteNote(noteId: number): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      await userRepo.deleteNote(noteId);
      this.notes = await userRepo.listNotesBySite(this.siteId);
      this.getUIContext().getPromptAction()
        .showToast({ message: '笔记已删除', duration: 1500 });
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'deleteNote failed: %{public}s', JSON.stringify(err));
    }
  }

  async toggleTag(tagId: number): Promise<void> {
    if (!this.isFav || this.favId <= 0) {
      return;
    }
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const userRepo: UserDataRepository = new UserDataRepository(store);
      if (this.boundTagIds.includes(tagId)) {
        await userRepo.unbindTagFromFavorite(this.favId, tagId);
        this.boundTagIds = this.boundTagIds.filter((id: number): boolean => id !== tagId);
      } else {
        await userRepo.bindTagToFavorite(this.favId, tagId);
        const next: number[] = this.boundTagIds.slice(0);
        next.push(tagId);
        this.boundTagIds = next;
      }
      CloudSyncService.pushFavorites(getContext(this));
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'toggleTag failed: %{public}s', JSON.stringify(err));
    }
  }

  build() {
    Scroll() {
      Column() {
        Row() {
          Text('←')
            .fontSize(22)
            .fontColor('#111827')
            .onClick(() => {
              router.back();
            })
          Text('遗址详情')
            .fontSize(16)
            .fontColor(COLOR_TEXT_SECONDARY)
            .margin({ left: 12 })
        }
        .width('100%')

        if (this.site === undefined) {
          Column({ space: 14 }) {
            Text(this.loaded ? '未找到该遗址' : '加载中…')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor('#111827')
            if (this.loaded) {
              Text('该遗址不存在或已下线')
                .fontSize(13)
                .fontColor(COLOR_TEXT_TERTIARY)
              Button('返回')
                .backgroundColor(COLOR_PRIMARY)
                .margin({ top: 8 })
                .onClick(() => {
                  router.back();
                })
            }
          }
          .width('100%')
          .margin({ top: 120 })
        } else {
          Row() {
            Text(this.site.era)
              .fontSize(11)
              .fontColor('#FFFFFF')
              .backgroundColor(eraColor(this.site.era))
              .borderRadius(4)
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            Text(this.site.name)
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor('#111827')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ left: 8 })
              .layoutWeight(1)
          }
          .width('100%')
          .margin({ top: 16 })

          Text(`${this.site.city} · ${this.site.type} · ${this.site.lng.toFixed(3)}, ${this.site.lat.toFixed(3)}`)
            .fontSize(12)
            .fontColor(COLOR_TEXT_SECONDARY)
            .width('100%')
            .margin({ top: 6 })

          if (this.ossImages.length > 0) {
            Swiper() {
              ForEach(this.ossImages, (url: string) => {
                Image(url)
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Cover)
                  .alt($r('app.media.startIcon'))
              }, (url: string) => url)
            }
            .width('100%')
            .height(200)
            .borderRadius(12)
            .clip(true)
            .autoPlay(this.ossImages.length > 1)
            .loop(this.ossImages.length > 1)
            .interval(4000)
            .duration(500)
            .indicator(this.ossImages.length > 1)
            .margin({ top: 14 })
          } else if (this.imageFiles.length > 0) {
            Swiper() {
              ForEach(this.imageFiles, (file: string) => {
                Image($rawfile(file))
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Cover)
              }, (file: string) => file)
            }
            .width('100%')
            .height(200)
            .borderRadius(12)
            .clip(true)
            .autoPlay(this.imageFiles.length > 1)
            .loop(this.imageFiles.length > 1)
            .interval(4000)
            .duration(500)
            .indicator(this.imageFiles.length > 1)
            .margin({ top: 14 })
          } else {
            Column({ space: 10 }) {
              Text(this.firstPoemLine())
                .fontSize(15)
                .fontColor('#FFFFFF')
                .lineHeight(24)
                .textAlign(TextAlign.Center)
              Text('遗址影像整理中')
                .fontSize(11)
                .fontColor('#CCFFFFFF')
            }
            .width('100%')
            .height(170)
            .borderRadius(12)
            .justifyContent(FlexAlign.Center)
            .padding({ left: 24, right: 24 })
            .linearGradient({
              angle: 135,
              colors: [[eraColor(this.site.era), 0.0], ['#1F2937', 1.0]]
            })
            .margin({ top: 14 })
          }

          Row({ space: 10 }) {
            Button(this.isFav ? '★ 已收藏' : '☆ 收藏')
              .layoutWeight(1)
              .height(44)
              .fontSize(16)
              .backgroundColor(this.isFav ? COLOR_FAVORITE : COLOR_PRIMARY)
              .onClick(() => {
                this.toggleFavorite();
              })
            Button('3D漫游')
              .layoutWeight(1)
              .height(44)
              .fontSize(16)
              .backgroundColor(COLOR_PRIMARY)
              .onClick(() => {
                if (this.site !== undefined) {
                  RouteUtil.goTwinScene(this.siteId);
                }
              })
            Button('导航')
              .layoutWeight(1)
              .height(44)
              .fontSize(16)
              .backgroundColor(COLOR_PRIMARY)
              .onClick(() => {
                this.startNavigation();
              })
          }
          .width('100%')
          .margin({ top: 16 })

          Column() {
            CollapseSection({
              title: '图文简介',
              expanded: this.expIntro,
              onToggle: (): void => {
                this.expIntro = !this.expIntro;
              },
              content: (): void => {
                this.sectionIntro()
              }
            })
            CollapseSection({
              title: '考古发现',
              expanded: this.expArch,
              onToggle: (): void => {
                this.expArch = !this.expArch;
              },
              content: (): void => {
                this.sectionArch()
              }
            })
            CollapseSection({
              title: '历史事件',
              expanded: this.expEvents,
              onToggle: (): void => {
                this.expEvents = !this.expEvents;
              },
              content: (): void => {
                this.sectionEvents()
              }
            })
            CollapseSection({
              title: '诗词歌赋',
              expanded: this.expPoems,
              onToggle: (): void => {
                this.expPoems = !this.expPoems;
              },
              content: (): void => {
                this.sectionPoems()
              }
            })
            CollapseSection({
              title: '文旅信息',
              expanded: this.expTourism,
              onToggle: (): void => {
                this.expTourism = !this.expTourism;
              },
              content: (): void => {
                this.sectionTourism()
              }
            })
            CollapseSection({
              title: '我的笔记',
              expanded: this.expNotes,
              onToggle: (): void => {
                this.expNotes = !this.expNotes;
              },
              content: (): void => {
                this.sectionNotes()
              }
            })
            CollapseSection({
              title: '标签',
              expanded: this.expTags,
              onToggle: (): void => {
                this.expTags = !this.expTags;
              },
              content: (): void => {
                this.sectionTags()
              }
            })
          }
          .width('100%')
          .margin({ top: 16 })
        }
      }
      .padding(16)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  sectionIntro() {
    Text(this.site === undefined ? '' : this.site.intro)
      .fontSize(14)
      .fontColor(COLOR_TEXT_SECONDARY)
      .lineHeight(22)
  }

  @Builder
  sectionArch() {
    Text(this.site === undefined ? '' : this.site.archaeology)
      .fontSize(14)
      .fontColor(COLOR_TEXT_SECONDARY)
      .lineHeight(22)
  }

  @Builder
  sectionEvents() {
    Text(this.site === undefined ? '' : this.site.events)
      .fontSize(14)
      .fontColor(COLOR_TEXT_SECONDARY)
      .lineHeight(22)
  }

  @Builder
  poemBlock(p: PoemEntry) {
    Column({ space: 6 }) {
      Text(`《${p.title}》`)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor('#111827')
        .textAlign(TextAlign.Center)
      Text(p.author)
        .fontSize(12)
        .fontColor(COLOR_TEXT_TERTIARY)
      ForEach(p.body.split('\n'), (line: string) => {
        Text(line)
          .fontSize(14)
          .fontColor(COLOR_TEXT_SECONDARY)
          .lineHeight(24)
          .textAlign(TextAlign.Center)
      }, (line: string, index: number) => `${index}-${line}`)
      if (p.note !== '') {
        Text(`注：${p.note}`)
          .fontSize(12)
          .fontColor(COLOR_TEXT_TERTIARY)
          .lineHeight(18)
          .textAlign(TextAlign.Start)
          .margin({ top: 2 })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding(12)
    .backgroundColor('#F9FAFB')
    .borderRadius(10)
    .margin({ bottom: 10 })
  }

  @Builder
  sectionPoems() {
    Column() {
      ForEach(this.site === undefined ? [] : this.site.poemList, (p: PoemEntry) => {
        this.poemBlock(p)
      }, (p: PoemEntry) => `${p.title}-${p.author}`)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  sectionTourism() {
    Text(this.site === undefined ? '' : this.site.tourism)
      .fontSize(14)
      .fontColor(COLOR_TEXT_SECONDARY)
      .lineHeight(22)
  }

  @Builder
  sectionNotes() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        TextInput({ placeholder: '记录你的想法…', text: this.noteInput })
          .layoutWeight(1)
          .height(40)
          .fontSize(14)
          .backgroundColor(COLOR_UNSELECTED)
          .borderRadius(8)
          .onChange((value: string): void => {
            this.noteInput = value;
          })
        Text('保存')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_PRIMARY)
          .onClick(() => {
            this.saveNote();
          })
      }
      .width('100%')

      if (this.notes.length === 0) {
        Text('还没有笔记，写下第一条吧')
          .fontSize(13)
          .fontColor(COLOR_TEXT_TERTIARY)
      }
      ForEach(this.notes, (note: Note) => {
        Column({ space: 4 }) {
          Row() {
            Text(formatTime(note.updatedAt))
              .fontSize(11)
              .fontColor(COLOR_TEXT_TERTIARY)
              .layoutWeight(1)
            Text('删除')
              .fontSize(12)
              .fontColor(COLOR_DANGER)
              .onClick(() => {
                this.confirmDeleteNote(note.id);
              })
          }
          .width('100%')
          Text(note.content)
            .fontSize(14)
            .fontColor('#111827')
            .lineHeight(20)
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding(10)
        .backgroundColor('#FFFFFF')
        .borderRadius(8)
      }, (note: Note) => note.id.toString())
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  sectionTags() {
    Column({ space: 8 }) {
      if (!this.isFav) {
        Text('收藏后可为该遗址绑定标签')
          .fontSize(12)
          .fontColor(COLOR_TEXT_TERTIARY)
      }
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.tags, (tag: Tag) => {
          Text(tag.name)
            .fontSize(13)
            .fontColor(this.boundTagIds.includes(tag.id) ? COLOR_PRIMARY : COLOR_TEXT_SECONDARY)
            .backgroundColor(this.boundTagIds.includes(tag.id) ? COLOR_SELECTED : COLOR_UNSELECTED)
            .borderRadius(14)
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .margin({ right: 8, bottom: 8 })
            .onClick(() => {
              this.toggleTag(tag.id);
            })
        }, (tag: Tag) => tag.id.toString() + (this.boundTagIds.includes(tag.id) ? '_on' : '_off'))
      }
      .width('100%')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
