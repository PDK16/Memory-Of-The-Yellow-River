import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError, emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { fileUri } from '@kit.CoreFileKit';
import { DbHelper } from '../repository/DbHelper';
import { GuideRepository } from '../repository/GuideRepository';
import { Guide, GuideMedia, EVENT_GUIDES_CHANGED } from '../model/Guide';
import { formatTime } from '../common/utils/TimeUtil';
import {
  COLOR_DANGER,
  COLOR_PRIMARY,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'GuidePage';

@Component
export struct GuidePage {
  @State guides: Guide[] = [];
  @State loaded: boolean = false;
  private onGuidesChanged = (data: emitter.EventData): void => {
    this.loadGuides();
  };

  aboutToAppear(): void {
    this.loadGuides();
    const event: emitter.InnerEvent = { eventId: EVENT_GUIDES_CHANGED };
    emitter.on(event, this.onGuidesChanged);
  }

  aboutToDisappear(): void {
    emitter.off(EVENT_GUIDES_CHANGED, this.onGuidesChanged);
  }

  private viewGuide(id: number): void {
    const params: Record<string, Object> = { 'guideId': id };
    router.pushUrl({ url: 'pages/GuideDetailPage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'pushUrl GuideDetailPage failed: %{public}s', JSON.stringify(error));
      });
  }

  private async loadGuides(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: GuideRepository = new GuideRepository(store);
      this.guides = await repo.listGuides();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'loadGuides failed: %{public}s', JSON.stringify(err));
    }
    this.loaded = true;
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  private goEdit(): void {
    router.pushUrl({ url: 'pages/GuideEditPage' })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'pushUrl GuideEditPage failed: %{public}s', JSON.stringify(error));
      });
  }

  /** 分享攻略：文本记录 + 图片/视频记录（优先原始媒体库 uri，沙箱路径兜底转 file:// uri） */
  private shareGuide(guide: Guide): void {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    try {
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: utd.UniformDataType.PLAIN_TEXT,
        title: guide.title,
        content: `【${guide.title}】\n${guide.content}\n—— 来自「豫河文脉」`
      });
      for (let i = 0; i < guide.media.length; i++) {
        const m: GuideMedia = guide.media[i];
        const uri: string = m.uri !== '' ? m.uri : fileUri.getUriFromPath(m.path);
        if (uri === '') {
          continue;
        }
        data.addRecord({
          utd: m.kind === 'video' ? utd.UniformDataType.VIDEO : utd.UniformDataType.IMAGE,
          uri: uri,
          title: guide.title
        });
      }
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      controller.show(context, {
        previewMode: guide.media.length > 0
          ? systemShare.SharePreviewMode.DETAIL
          : systemShare.SharePreviewMode.DEFAULT,
        selectionMode: systemShare.SelectionMode.SINGLE
      });
    } catch (error) {
      hilog.warn(0x0000, TAG, 'shareGuide failed: %{public}s', JSON.stringify(error));
      this.toast('分享面板拉起失败');
    }
  }

  private confirmDelete(guide: Guide): void {
    AlertDialog.show({
      title: '删除攻略',
      message: `确定删除「${guide.title}」吗？删除后不可恢复。`,
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: COLOR_DANGER,
        action: (): void => {
          this.deleteGuide(guide.id);
        }
      },
      cancel: (): void => {
      }
    });
  }

  private async deleteGuide(id: number): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: GuideRepository = new GuideRepository(store);
      await repo.deleteGuide(id);
      this.toast('攻略已删除');
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'deleteGuide failed: %{public}s', JSON.stringify(err));
      this.toast('删除失败，请重试');
    }
    await this.loadGuides();
  }

  private imageCount(guide: Guide): number {
    let n: number = 0;
    for (let i = 0; i < guide.media.length; i++) {
      if (guide.media[i].kind === 'image') {
        n++;
      }
    }
    return n;
  }

  private videoCount(guide: Guide): number {
    let n: number = 0;
    for (let i = 0; i < guide.media.length; i++) {
      if (guide.media[i].kind === 'video') {
        n++;
      }
    }
    return n;
  }

  @Builder
  guideCard(guide: Guide) {
    Column({ space: 8 }) {
      if (guide.cover !== '') {
        Image(fileUri.getUriFromPath(guide.cover))
          .width('100%')
          .height(150)
          .borderRadius(10)
          .objectFit(ImageFit.Cover)
          .alt($r('app.media.startIcon'))
      }
      Text(guide.title)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor('#111827')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      if (guide.content !== '') {
        Text(guide.content)
          .fontSize(13)
          .fontColor(COLOR_TEXT_SECONDARY)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      Row({ space: 10 }) {
        Text(guide.author)
          .fontSize(11)
          .fontColor(COLOR_TEXT_TERTIARY)
        Text(formatTime(guide.updatedAt))
          .fontSize(11)
          .fontColor(COLOR_TEXT_TERTIARY)
        if (this.imageCount(guide) > 0) {
          Text(`📷 ${this.imageCount(guide)}`)
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        if (this.videoCount(guide) > 0) {
          Text(`🎬 ${this.videoCount(guide)}`)
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        Blank()
        Text('分享')
          .fontSize(13)
          .fontColor(COLOR_PRIMARY)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .onClick(() => {
            this.shareGuide(guide);
          })
        Text('删除')
          .fontSize(13)
          .fontColor(COLOR_DANGER)
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .onClick(() => {
            this.confirmDelete(guide);
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#F9FAFB')
    .borderRadius(14)
    .alignItems(HorizontalAlign.Start)
    .onClick(() => {
      this.viewGuide(guide.id);
    })
  }

  build() {
    Column() {
      Row() {
        Text('旅游攻略')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .layoutWeight(1)
        Text('+ 写攻略')
          .fontSize(13)
          .fontColor('#FFFFFF')
          .backgroundColor(COLOR_PRIMARY)
          .borderRadius(999)
          .padding({ left: 14, right: 14, top: 7, bottom: 7 })
          .onClick(() => {
            this.goEdit();
          })
      }
      .width('100%')

      if (this.guides.length === 0) {
        Column({ space: 8 }) {
          Text(this.loaded ? '还没有攻略' : '加载中…')
            .fontSize(15)
            .fontColor(COLOR_TEXT_SECONDARY)
          if (this.loaded) {
            Text('点右上角「写攻略」，记录你的黄河之旅')
              .fontSize(12)
              .fontColor(COLOR_TEXT_TERTIARY)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 14 }) {
          ForEach(this.guides, (guide: Guide) => {
            ListItem() {
              this.guideCard(guide)
            }
          }, (guide: Guide) => guide.id.toString())
        }
        .width('100%')
        .layoutWeight(1)
        .margin({ top: 14 })
        .scrollBar(BarState.Off)
      }
    }
    .padding({ left: 16, right: 16, top: 14, bottom: 16 })
    .width('100%')
    .height('100%')
    .backgroundColor(COLOR_UNSELECTED)
  }
}
