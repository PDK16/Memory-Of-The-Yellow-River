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
  COLOR_TEXT_TERTIARY
} from '../common/constants/Constants';

const TAG = 'GuideDetailPage';

/** 攻略详情：查看全文/媒体，支持分享、编辑、删除 */
@Entry
@Component
struct GuideDetailPage {
  @State guide: Guide | undefined = undefined;
  @State loaded: boolean = false;
  private guideId: number = -1;
  private onGuidesChanged = (data: emitter.EventData): void => {
    this.loadGuide();
  };

  aboutToAppear(): void {
    const params: Object | undefined = router.getParams();
    if (params !== undefined && params !== null) {
      const record: Record<string, Object> = params as Record<string, Object>;
      const rawId: Object | undefined = record['guideId'];
      if (typeof rawId === 'number') {
        this.guideId = rawId;
      }
    }
    this.loadGuide();
    const event: emitter.InnerEvent = { eventId: EVENT_GUIDES_CHANGED };
    emitter.on(event, this.onGuidesChanged);
  }

  aboutToDisappear(): void {
    emitter.off(EVENT_GUIDES_CHANGED, this.onGuidesChanged);
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  private async loadGuide(): Promise<void> {
    if (this.guideId < 0) {
      this.loaded = true;
      return;
    }
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: GuideRepository = new GuideRepository(store);
      this.guide = await repo.getGuideById(this.guideId);
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'loadGuide failed: %{public}s', JSON.stringify(err));
    }
    this.loaded = true;
  }

  private goEdit(): void {
    const params: Record<string, Object> = { 'guideId': this.guideId };
    router.pushUrl({ url: 'pages/GuideEditPage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'pushUrl GuideEditPage failed: %{public}s', JSON.stringify(error));
      });
  }

  /** 分享攻略：文本记录 + 图片/视频记录（优先原始媒体库 uri，沙箱路径兜底转 file:// uri） */
  private shareGuide(): void {
    const g: Guide | undefined = this.guide;
    if (g === undefined) {
      return;
    }
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    try {
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: utd.UniformDataType.PLAIN_TEXT,
        title: g.title,
        content: `【${g.title}】\n${g.content}\n—— 来自「豫河文脉」`
      });
      for (let i = 0; i < g.media.length; i++) {
        const m: GuideMedia = g.media[i];
        const uri: string = m.uri !== '' ? m.uri : fileUri.getUriFromPath(m.path);
        if (uri === '') {
          continue;
        }
        data.addRecord({
          utd: m.kind === 'video' ? utd.UniformDataType.VIDEO : utd.UniformDataType.IMAGE,
          uri: uri,
          title: g.title
        });
      }
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      controller.show(context, {
        previewMode: g.media.length > 0
          ? systemShare.SharePreviewMode.DETAIL
          : systemShare.SharePreviewMode.DEFAULT,
        selectionMode: systemShare.SelectionMode.SINGLE
      });
    } catch (error) {
      hilog.warn(0x0000, TAG, 'shareGuide failed: %{public}s', JSON.stringify(error));
      this.toast('分享面板拉起失败');
    }
  }

  private confirmDelete(): void {
    const g: Guide | undefined = this.guide;
    if (g === undefined) {
      return;
    }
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
          this.removeGuide();
        }
      },
      cancel: (): void => {
      }
    });
  }

  private async removeGuide(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: GuideRepository = new GuideRepository(store);
      await repo.deleteGuide(this.guideId);
      emitter.emit({ eventId: EVENT_GUIDES_CHANGED });
      this.toast('攻略已删除');
      router.back();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'removeGuide failed: %{public}s', JSON.stringify(err));
      this.toast('删除失败，请重试');
    }
  }

  private imageCount(g: Guide): number {
    let n: number = 0;
    for (let i = 0; i < g.media.length; i++) {
      if (g.media[i].kind === 'image') {
        n++;
      }
    }
    return n;
  }

  private videoCount(g: Guide): number {
    let n: number = 0;
    for (let i = 0; i < g.media.length; i++) {
      if (g.media[i].kind === 'video') {
        n++;
      }
    }
    return n;
  }

  private metaText(g: Guide): string {
    let meta: string = `${g.author} · ${formatTime(g.updatedAt)}`;
    if (this.imageCount(g) > 0) {
      meta += ` · 📷 ${this.imageCount(g)}`;
    }
    if (this.videoCount(g) > 0) {
      meta += ` · 🎬 ${this.videoCount(g)}`;
    }
    return meta;
  }

  @Builder
  mediaTile(m: GuideMedia, index: number) {
    if (m.kind === 'video') {
      Column({ space: 4 }) {
        Text('🎬')
          .fontSize(24)
        Text('视频')
          .fontSize(11)
          .fontColor('#FFFFFF')
      }
      .width(100)
      .height(100)
      .borderRadius(10)
      .backgroundColor('#374151')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .margin({ right: 8, bottom: 8 })
    } else {
      Image(fileUri.getUriFromPath(m.path))
        .width(100)
        .height(100)
        .borderRadius(10)
        .objectFit(ImageFit.Cover)
        .alt($r('app.media.startIcon'))
        .margin({ right: 8, bottom: 8 })
    }
  }

  @Builder
  detailBody(g: Guide) {
    if (g.cover !== '') {
      Image(fileUri.getUriFromPath(g.cover))
        .width('100%')
        .height(200)
        .borderRadius(12)
        .objectFit(ImageFit.Cover)
        .alt($r('app.media.startIcon'))
    }
    Text(g.title)
      .fontSize(20)
      .fontWeight(FontWeight.Bold)
      .fontColor('#111827')
      .width('100%')
    Text(this.metaText(g))
      .fontSize(12)
      .fontColor(COLOR_TEXT_TERTIARY)
      .width('100%')
    if (g.content !== '') {
      Text(g.content)
        .fontSize(14)
        .fontColor(COLOR_TEXT_SECONDARY)
        .lineHeight(24)
        .width('100%')
    }
    if (g.media.length > 0) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(g.media, (m: GuideMedia, index: number) => {
          this.mediaTile(m, index)
        }, (m: GuideMedia, index: number) => `${m.kind}-${m.path}-${index}`)
      }
      .width('100%')
      .margin({ top: 2 })
    }
  }

  build() {
    Column() {
      Row() {
        Text('返回')
          .fontSize(14)
          .fontColor(COLOR_TEXT_SECONDARY)
          .padding({ top: 6, bottom: 6 })
          .onClick(() => {
            router.back();
          })
        Text('攻略详情')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')

      if (this.guide === undefined) {
        Column({ space: 8 }) {
          Text(this.loaded ? '攻略不存在或已被删除' : '加载中…')
            .fontSize(15)
            .fontColor(COLOR_TEXT_SECONDARY)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Scroll() {
          Column({ space: 12 }) {
            this.detailBody(this.guide)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({ top: 10, bottom: 10 })
        }
        .align(Alignment.Top)
        .layoutWeight(1)
        .scrollBar(BarState.Off)

        Row({ space: 12 }) {
          Text('分享')
            .fontSize(14)
            .fontColor(COLOR_PRIMARY)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 10, bottom: 10 })
            .borderRadius(999)
            .border({ width: 1, color: '#E5E7EB' })
            .onClick(() => {
              this.shareGuide();
            })
          Text('编辑')
            .fontSize(14)
            .fontColor('#FFFFFF')
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 10, bottom: 10 })
            .borderRadius(999)
            .backgroundColor(COLOR_PRIMARY)
            .onClick(() => {
              this.goEdit();
            })
          Text('删除')
            .fontSize(14)
            .fontColor(COLOR_DANGER)
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .padding({ top: 10, bottom: 10 })
            .borderRadius(999)
            .border({ width: 1, color: '#FCA5A5' })
            .onClick(() => {
              this.confirmDelete();
            })
        }
        .width('100%')
        .margin({ top: 12 })
      }
    }
    .padding({ left: 16, right: 16, top: 14, bottom: 16 })
    .width('100%')
    .height('100%')
  }
}
