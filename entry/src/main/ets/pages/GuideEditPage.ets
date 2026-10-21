import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError, emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { DbHelper } from '../repository/DbHelper';
import { GuideRepository } from '../repository/GuideRepository';
import { Guide, GuideMedia, EVENT_GUIDES_CHANGED } from '../model/Guide';
import { AuthService } from '../services/AuthService';
import { CloudBizService, GuideModerationResult } from '../services/CloudBizService';
import {
  COLOR_PRIMARY,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'GuideEditPage';
const MAX_IMAGES: number = 9;

/** 编辑中的媒体条目：kind 为 'image' | 'video'，uri 为新选媒体库 uri，path 为已有媒体沙箱路径（新选为空串） */
interface EditMedia {
  kind: string;
  uri: string;
  path: string;
}

@Entry
@Component
struct GuideEditPage {
  @State titleInput: string = '';
  @State contentInput: string = '';
  @State mediaItems: EditMedia[] = [];
  @State publishing: boolean = false;
  /** AI 合规检测进行中（发布按钮显示"AI 检测中…"并禁止重复点击） */
  @State checking: boolean = false;
  @State editId: number = -1;
  private authSvc: AuthService = new AuthService();
  private cloudSvc: CloudBizService = new CloudBizService();

  aboutToAppear(): void {
    const params: Object | undefined = router.getParams();
    if (params === undefined || params === null) {
      return;
    }
    const record: Record<string, Object> = params as Record<string, Object>;
    const rawId: Object | undefined = record['guideId'];
    if (typeof rawId === 'number') {
      this.editId = rawId;
      this.loadForEdit(rawId);
    }
  }

  /** 编辑模式：按 id 载入原攻略内容 */
  private async loadForEdit(id: number): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: GuideRepository = new GuideRepository(store);
      const guide: Guide | undefined = await repo.getGuideById(id);
      if (guide === undefined) {
        this.toast('攻略不存在或已删除');
        return;
      }
      this.titleInput = guide.title;
      this.contentInput = guide.content;
      const items: EditMedia[] = [];
      for (let i = 0; i < guide.media.length; i++) {
        items.push({
          kind: guide.media[i].kind,
          uri: guide.media[i].uri,
          path: guide.media[i].path
        });
      }
      this.mediaItems = items;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'loadForEdit failed: %{public}s', JSON.stringify(err));
    }
  }

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  private imageCount(): number {
    let n: number = 0;
    for (let i = 0; i < this.mediaItems.length; i++) {
      if (this.mediaItems[i].kind === 'image') {
        n++;
      }
    }
    return n;
  }

  private hasVideo(): boolean {
    for (let i = 0; i < this.mediaItems.length; i++) {
      if (this.mediaItems[i].kind === 'video') {
        return true;
      }
    }
    return false;
  }

  private removeMedia(index: number): void {
    this.mediaItems.splice(index, 1);
  }

  private async pickPhotos(): Promise<void> {
    const remain: number = MAX_IMAGES - this.imageCount();
    if (remain <= 0) {
      this.toast(`最多选择 ${MAX_IMAGES} 张图片`);
      return;
    }
    try {
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = remain;
      const result: photoAccessHelper.PhotoSelectResult = await picker.select(options);
      for (let i = 0; i < result.photoUris.length; i++) {
        this.mediaItems.push({ kind: 'image', uri: result.photoUris[i], path: '' });
      }
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'pickPhotos failed: %{public}s', JSON.stringify(err));
    }
  }

  private async pickVideo(): Promise<void> {
    if (this.hasVideo()) {
      this.toast('最多添加 1 个视频');
      return;
    }
    try {
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.VIDEO_TYPE;
      options.maxSelectNumber = 1;
      const result: photoAccessHelper.PhotoSelectResult = await picker.select(options);
      for (let i = 0; i < result.photoUris.length; i++) {
        this.mediaItems.push({ kind: 'video', uri: result.photoUris[i], path: '' });
      }
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'pickVideo failed: %{public}s', JSON.stringify(err));
    }
  }

  /** 把选中媒体拷贝到沙箱 filesDir/guides/（媒体库临时授权重启后会失效，需持久化一份用于列表展示） */
  private copyToSandbox(context: common.UIAbilityContext, item: EditMedia, index: number): string {
    const dir: string = `${context.filesDir}/guides`;
    if (!fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true);
    }
    const ext: string = item.kind === 'video' ? '.mp4' : '.jpg';
    const dest: string = `${dir}/guide_${Date.now()}_${index}${ext}`;
    const src = fileIo.openSync(item.uri, fileIo.OpenMode.READ_ONLY);
    try {
      const dst = fileIo.openSync(dest, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
      try {
        fileIo.copyFileSync(src.fd, dst.fd);
      } finally {
        fileIo.closeSync(dst);
      }
    } finally {
      fileIo.closeSync(src);
    }
    return dest;
  }

  private async publish(): Promise<void> {
    const title: string = this.titleInput.trim();
    if (title === '') {
      this.toast('请填写攻略标题');
      return;
    }
    if (this.publishing || this.checking) {
      return;
    }
    // ---------- AI 内容合规与真实性检测 ----------
    this.checking = true;
    const moderation: GuideModerationResult =
      await this.cloudSvc.moderateGuide(title, this.contentInput.trim());
    this.checking = false;
    if (moderation.status === 'block') {
      // 检测不通过：弹窗提示原因并取消发布
      AlertDialog.show({
        title: '发布未通过 AI 审核',
        message: `${moderation.reason}\n\n请修改内容后重新发布。`,
        confirm: {
          value: '去修改',
          action: (): void => {
          }
        },
        cancel: (): void => {
        }
      });
      return;
    }
    if (moderation.status === 'unavailable') {
      // AI 服务不可达：放行发布但明确提示未检测
      this.toast('AI 审核服务暂不可用，本次发布未检测');
    }
    this.publishing = true;
    try {
      const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      const media: GuideMedia[] = [];
      let cover: string = '';
      for (let i = 0; i < this.mediaItems.length; i++) {
        const item: EditMedia = this.mediaItems[i];
        let path: string = item.path;
        if (path === '') {
          try {
            path = this.copyToSandbox(context, item, i);
          } catch (error) {
            hilog.warn(0x0000, TAG, 'copy media %{public}d failed, skip', i);
            continue;
          }
        }
        media.push({ kind: item.kind, path: path, uri: item.uri });
        if (cover === '' && item.kind === 'image') {
          cover = path;
        }
      }
      if (cover === '' && media.length > 0) {
        cover = media[0].path;
      }
      const store = await DbHelper.getRdbStore(context);
      const repo: GuideRepository = new GuideRepository(store);
      const mediaJson: string = JSON.stringify(media);
      const now: number = Date.now();
      if (this.editId >= 0) {
        await repo.updateGuide(this.editId, title, this.contentInput.trim(), cover, mediaJson, now);
        emitter.emit({ eventId: EVENT_GUIDES_CHANGED });
        this.toast('攻略已更新');
      } else {
        const saved = await this.authSvc.loadSaved(context);
        const author: string = saved === undefined ? '游客' : saved.username;
        await repo.addGuide(title, this.contentInput.trim(), cover, mediaJson, author, now);
        emitter.emit({ eventId: EVENT_GUIDES_CHANGED });
        this.toast('攻略已发布');
      }
      router.back();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'publish failed: %{public}s', JSON.stringify(err));
      this.toast('保存失败，请重试');
      this.publishing = false;
    }
  }

  @Builder
  mediaTile(item: EditMedia, index: number) {
    Stack({ alignContent: Alignment.TopEnd }) {
      if (item.kind === 'image') {
        Image(item.path !== '' ? fileUri.getUriFromPath(item.path) : item.uri)
          .width(92)
          .height(92)
          .borderRadius(10)
          .objectFit(ImageFit.Cover)
          .alt($r('app.media.startIcon'))
      } else {
        Column({ space: 4 }) {
          Text('🎬')
            .fontSize(24)
          Text('视频')
            .fontSize(11)
            .fontColor('#FFFFFF')
        }
        .width(92)
        .height(92)
        .borderRadius(10)
        .backgroundColor('#374151')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
      Text('✕')
        .fontSize(12)
        .fontColor('#FFFFFF')
        .backgroundColor('rgba(0,0,0,0.55)')
        .borderRadius(10)
        .padding({ left: 5, right: 5, top: 2, bottom: 2 })
        .margin(4)
        .onClick(() => {
          this.removeMedia(index);
        })
    }
    .margin({ right: 8, bottom: 8 })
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
        Text(this.editId >= 0 ? '编辑攻略' : '写攻略')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
        Text(this.checking ? 'AI 检测中…' : (this.publishing ? '保存中…' : (this.editId >= 0 ? '保存' : '发布')))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.publishing || this.checking ? COLOR_TEXT_TERTIARY : COLOR_PRIMARY)
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .onClick(() => {
            this.publish();
          })
      }
      .width('100%')

      Scroll() {
        Column({ space: 14 }) {
          TextInput({ placeholder: '标题（必填），如：壶口瀑布两日行', text: this.titleInput })
            .height(46)
            .fontSize(15)
            .backgroundColor(COLOR_UNSELECTED)
            .borderRadius(10)
            .onChange((value: string) => {
              this.titleInput = value;
            })

          TextArea({ placeholder: '记录行程见闻、遗址感悟、实用 tips…', text: this.contentInput })
            .height(150)
            .fontSize(14)
            .backgroundColor(COLOR_UNSELECTED)
            .borderRadius(10)
            .onChange((value: string) => {
              this.contentInput = value;
            })

          Column({ space: 6 }) {
            Text('添加图片 / 视频')
              .fontSize(13)
              .fontColor(COLOR_TEXT_SECONDARY)
              .width('100%')

            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.mediaItems, (item: EditMedia, index: number) => {
                this.mediaTile(item, index)
              }, (item: EditMedia, index: number) => `${item.uri}-${index}`)

              if (this.imageCount() < MAX_IMAGES) {
                Column() {
                  Text('+')
                    .fontSize(26)
                    .fontColor(COLOR_TEXT_TERTIARY)
                  Text('照片')
                    .fontSize(11)
                    .fontColor(COLOR_TEXT_TERTIARY)
                }
                .width(92)
                .height(92)
                .borderRadius(10)
                .backgroundColor(COLOR_UNSELECTED)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .margin({ right: 8, bottom: 8 })
                .onClick(() => {
                  this.pickPhotos();
                })
              }
              if (!this.hasVideo()) {
                Column() {
                  Text('+')
                    .fontSize(26)
                    .fontColor(COLOR_TEXT_TERTIARY)
                  Text('视频')
                    .fontSize(11)
                    .fontColor(COLOR_TEXT_TERTIARY)
                }
                .width(92)
                .height(92)
                .borderRadius(10)
                .backgroundColor(COLOR_UNSELECTED)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .margin({ right: 8, bottom: 8 })
                .onClick(() => {
                  this.pickVideo();
                })
              }
            }
            .width('100%')

            Text(`最多 ${MAX_IMAGES} 张图片和 1 个视频；图片将作为攻略封面`)
              .fontSize(11)
              .fontColor(COLOR_TEXT_TERTIARY)
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ top: 14, bottom: 20 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .padding({ left: 16, right: 16, top: 14, bottom: 16 })
    .width('100%')
    .height('100%')
  }
}
