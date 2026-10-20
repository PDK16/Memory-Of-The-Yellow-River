import { router } from '@kit.ArkUI';
import { BusinessError, emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { fileUri } from '@kit.CoreFileKit';
import { AuthService, SavedUser } from '../services/AuthService';
import { DbHelper } from '../repository/DbHelper';
import { GuideRepository } from '../repository/GuideRepository';
import { Guide, EVENT_GUIDES_CHANGED } from '../model/Guide';
import { formatTime } from '../common/utils/TimeUtil';
import {
  COLOR_DANGER,
  COLOR_PRIMARY,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'MyGuidesPage';

function goTo(route: string): void {
  router.pushUrl({ url: route })
    .catch((error: BusinessError) => {
      hilog.error(0x0000, TAG, 'pushUrl %{public}s failed: %{public}s', route, JSON.stringify(error));
    });
}

/** 我的攻略独立页：从"我的"页进入，管理当前作者的全部攻略 */
@Entry
@Component
struct MyGuidesPage {
  @State myGuides: Guide[] = [];
  @State guidesLoaded: boolean = false;
  @State savedUser: SavedUser | undefined = undefined;
  private authSvc: AuthService = new AuthService();

  private onGuidesChanged = (data: emitter.EventData): void => {
    this.loadMyGuides();
  };

  aboutToAppear(): void {
    this.loadMyGuides();
    const event: emitter.InnerEvent = { eventId: EVENT_GUIDES_CHANGED };
    emitter.on(event, this.onGuidesChanged);
  }

  aboutToDisappear(): void {
    emitter.off(EVENT_GUIDES_CHANGED, this.onGuidesChanged);
  }

  onPageShow(): void {
    this.loadMyGuides();
  }

  /** "我的攻略"按作者过滤：登录用用户名，未登录归入"游客" */
  private myAuthor(): string {
    return this.savedUser !== undefined ? this.savedUser.username : '游客';
  }

  private async loadMyGuides(): Promise<void> {
    try {
      this.savedUser = await this.authSvc.loadSaved(getContext(this));
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: GuideRepository = new GuideRepository(store);
      this.myGuides = await repo.listGuidesByAuthor(this.myAuthor());
    } catch (error) {
      hilog.warn(0x0000, TAG, 'loadMyGuides failed: %{public}s', JSON.stringify(error));
    }
    this.guidesLoaded = true;
  }

  private guideMeta(g: Guide): string {
    let imgs: number = 0;
    let vids: number = 0;
    for (let i = 0; i < g.media.length; i++) {
      if (g.media[i].kind === 'image') {
        imgs++;
      } else if (g.media[i].kind === 'video') {
        vids++;
      }
    }
    let meta: string = formatTime(g.updatedAt);
    if (imgs > 0) {
      meta += ` · 📷 ${imgs}`;
    }
    if (vids > 0) {
      meta += ` · 🎬 ${vids}`;
    }
    return meta;
  }

  private viewGuide(id: number): void {
    const params: Record<string, Object> = { 'guideId': id };
    router.pushUrl({ url: 'pages/GuideDetailPage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'pushUrl GuideDetailPage failed: %{public}s', JSON.stringify(error));
      });
  }

  private editGuide(id: number): void {
    const params: Record<string, Object> = { 'guideId': id };
    router.pushUrl({ url: 'pages/GuideEditPage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'pushUrl GuideEditPage failed: %{public}s', JSON.stringify(error));
      });
  }

  private confirmDeleteGuide(g: Guide): void {
    AlertDialog.show({
      title: '删除攻略',
      message: `确定删除「${g.title}」吗？删除后不可恢复。`,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: COLOR_DANGER,
        action: (): void => {
          this.deleteMyGuide(g.id);
        }
      },
      cancel: (): void => {
      }
    });
  }

  private async deleteMyGuide(id: number): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: GuideRepository = new GuideRepository(store);
      await repo.deleteGuide(id);
      emitter.emit({ eventId: EVENT_GUIDES_CHANGED });
      this.getUIContext().getPromptAction().showToast({ message: '攻略已删除', duration: 2000 });
    } catch (error) {
      hilog.warn(0x0000, TAG, 'deleteMyGuide failed: %{public}s', JSON.stringify(error));
      this.getUIContext().getPromptAction().showToast({ message: '删除失败，请重试', duration: 2000 });
    }
    await this.loadMyGuides();
  }

  /** 我的攻略卡片：封面缩略图 + 标题/meta + 查看/编辑/删除 */
  @Builder
  myGuideCard(g: Guide) {
    Row({ space: 12 }) {
      if (g.cover !== '') {
        Image(fileUri.getUriFromPath(g.cover))
          .width(64)
          .height(64)
          .borderRadius(10)
          .objectFit(ImageFit.Cover)
          .alt($r('app.media.startIcon'))
      } else {
        Column() {
          Text('📝')
            .fontSize(22)
        }
        .width(64)
        .height(64)
        .borderRadius(10)
        .backgroundColor('#F3F4F6')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
      Column({ space: 5 }) {
        Text(g.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.guideMeta(g))
          .fontSize(11)
          .fontColor(COLOR_TEXT_TERTIARY)
          .maxLines(1)
          .width('100%')
        Row({ space: 14 }) {
          Text('查看')
            .fontSize(12)
            .fontColor(COLOR_PRIMARY)
            .onClick(() => {
              this.viewGuide(g.id);
            })
          Text('编辑')
            .fontSize(12)
            .fontColor(COLOR_PRIMARY)
            .onClick(() => {
              this.editGuide(g.id);
            })
          Text('删除')
            .fontSize(12)
            .fontColor(COLOR_DANGER)
            .onClick(() => {
              this.confirmDeleteGuide(g);
            })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#F9FAFB')
    .borderRadius(12)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.viewGuide(g.id);
    })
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
        Text('我的攻略')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
        Text('+ 写攻略')
          .fontSize(12)
          .fontColor('#FFFFFF')
          .backgroundColor(COLOR_PRIMARY)
          .borderRadius(999)
          .padding({ left: 12, right: 12, top: 5, bottom: 5 })
          .onClick(() => {
            goTo('pages/GuideEditPage');
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 10, bottom: 6 })

      Scroll() {
        Column({ space: 10 }) {
          if (this.myGuides.length === 0) {
            Column({ space: 8 }) {
              Text('📝')
                .fontSize(36)
              Text(this.guidesLoaded ? '还没有自己的攻略' : '加载中…')
                .fontSize(14)
                .fontColor(COLOR_TEXT_SECONDARY)
              if (this.guidesLoaded) {
                Text('点右上角「写攻略」记录第一篇')
                  .fontSize(12)
                  .fontColor(COLOR_TEXT_TERTIARY)
              }
            }
            .width('100%')
            .padding({ top: 90, bottom: 90 })
            .alignItems(HorizontalAlign.Center)
          } else {
            ForEach(this.myGuides, (g: Guide) => {
              this.myGuideCard(g)
            }, (g: Guide) => g.id.toString())
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 30 })
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFFFF')
  }
}
