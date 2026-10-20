/**
 * 发布文字攻略页：
 * 1. 输入攻略标题（选填）与正文（必填，1000 字内）；
 * 2. 可选择配套图片（当前为模拟选图：渐变占位块，最多 9 张；接入后端后替换为 PhotoViewPicker 真实选图）；
 * 3. 点击"发布"写入本地模拟数据（GuideFeedStore）并返回，攻略 Tab 自动刷新显示新内容。
 */
import { router } from '@kit.ArkUI';
import { COLOR_TEXT_SECONDARY, COLOR_TEXT_TERTIARY, COLOR_UNSELECTED } from '../common/constants/Constants';
import { GuideFeedStore } from '../services/GuideFeedStore';

/** 正文最大字数 */
const MAX_CONTENT_LENGTH: number = 1000;
/** 配图最大张数 */
const MAX_IMAGE_COUNT: number = 9;
/** 可选配图池（模拟数据：'grad:起始色:结束色' 渐变占位标记） */
const IMAGE_POOL: string[] = [
  'grad:#FDE68A:#D97706',
  'grad:#FED7AA:#C2410C',
  'grad:#A7F3D0:#047857',
  'grad:#BAE6FD:#0369A1',
  'grad:#FBCFE8:#BE185D',
  'grad:#DDD6FE:#6D28D9'
];

@Entry
@Component
struct PublishTextGuidePage {
  /** 标题输入内容（选填） */
  @State titleInput: string = '';
  /** 正文输入内容（必填） */
  @State contentInput: string = '';
  /** 已选配图列表（模拟选图：渐变占位标记） */
  @State selectedImages: string[] = [];

  private store: GuideFeedStore = GuideFeedStore.getInstance();

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  /** 切换配图选中状态（最多 9 张） */
  private toggleImage(url: string): void {
    const exists: boolean = this.selectedImages.indexOf(url) >= 0;
    if (exists) {
      this.selectedImages = this.selectedImages.filter((img: string): boolean => img !== url);
      return;
    }
    if (this.selectedImages.length >= MAX_IMAGE_COUNT) {
      this.toast(`最多选择 ${MAX_IMAGE_COUNT} 张配图`);
      return;
    }
    this.selectedImages = this.selectedImages.concat([url]);
  }

  /** 解析渐变占位标记的颜色对 */
  private gradColors(url: string): Array<[ResourceColor, number]> {
    const parts: string[] = url.split(':');
    if (parts.length < 3) {
      return [['#E5E7EB', 0.0], ['#9CA3AF', 1.0]];
    }
    return [[parts[1], 0.0], [parts[2], 1.0]];
  }

  /** 校验并发布 */
  private submit(): void {
    const content: string = this.contentInput.trim();
    if (content === '') {
      this.toast('攻略内容不能为空');
      return;
    }
    // 写入本地模拟数据仓库，成功后攻略 Tab 通过 EVENT_FEED_CHANGED 事件自动刷新
    this.store.publishTextGuide(this.titleInput.trim(), content, this.selectedImages);
    this.toast('发布成功');
    router.back();
  }

  /** 配图选择单元格（选中态高亮 + 勾选角标） */
  @Builder
  imagePickerCell(url: string) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Column() {
        Text('配图')
          .fontSize(11)
          .fontColor('#FFFFFF')
          .opacity(0.8)
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .linearGradient({ angle: 135, colors: this.gradColors(url) })

      // 选中角标
      if (this.selectedImages.indexOf(url) >= 0) {
        SymbolGlyph($r('sys.symbol.checkmark_message_fill'))
          .fontSize(16)
          .fontColor(['#FFFFFF'])
          .margin(4)
      }
    }
    .width(100)
    .height(100)
    .borderRadius(10)
    .border({
      width: this.selectedImages.indexOf(url) >= 0 ? 2 : 1,
      color: this.selectedImages.indexOf(url) >= 0 ? '#111827' : '#E5E7EB'
    })
    .clip(true)
    .onClick(() => {
      this.toggleImage(url);
    })
  }

  build() {
    Column() {
      // 顶部标题栏
      Row() {
        Text('返回')
          .fontSize(14)
          .fontColor(COLOR_TEXT_SECONDARY)
          .padding({ top: 6, bottom: 6 })
          .onClick(() => {
            router.back();
          })
        Text('发布文字攻略')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')

      // 表单区（可滚动）
      Scroll() {
        Column({ space: 12 }) {
          // 标题（选填）
          TextInput({ placeholder: '标题（选填）' })
            .height(46)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(10)
            .maxLength(30)
            .onChange((value: string) => {
              this.titleInput = value;
            })

          // 正文（必填）
          TextArea({ placeholder: '分享你的黄河旅行攻略，让更多人看到…', text: this.contentInput })
            .height(160)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(10)
            .maxLength(MAX_CONTENT_LENGTH)
            .alignSelf(ItemAlign.Start)
            .onChange((value: string) => {
              this.contentInput = value;
            })
          Text(`正文 ${this.contentInput.length}/${MAX_CONTENT_LENGTH}`)
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
            .width('100%')
            .textAlign(TextAlign.End)

          // 配图选择区（模拟选图）
          Text(`添加配图（模拟选图，最多 ${MAX_IMAGE_COUNT} 张）`)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
            .width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(IMAGE_POOL, (url: string) => {
              this.imagePickerCell(url)
            }, (url: string) => url)
          }
          .width('100%')
          .padding({ bottom: 8 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ top: 6 })
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      // 发布按钮
      Text('发布')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .width('100%')
        .padding({ top: 12, bottom: 12 })
        .borderRadius(999)
        .backgroundColor('#111827')
        .margin({ top: 10 })
        .onClick(() => {
          this.submit();
        })
    }
    .padding({ left: 16, right: 16, top: 14, bottom: 16 })
    .width('100%')
    .height('100%')
    .backgroundColor(COLOR_UNSELECTED)
  }
}
