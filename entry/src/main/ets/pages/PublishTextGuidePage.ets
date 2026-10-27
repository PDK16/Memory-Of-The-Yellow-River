import { router } from '@kit.ArkUI';
import { COLOR_TEXT_SECONDARY, COLOR_TEXT_TERTIARY, COLOR_UNSELECTED } from '../common/constants/Constants';
import { GuideFeedStore } from '../services/GuideFeedStore';

const MAX_CONTENT_LENGTH: number = 1000;
const MAX_IMAGE_COUNT: number = 9;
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
  @State titleInput: string = '';
  @State contentInput: string = '';
  @State selectedImages: string[] = [];

  private store: GuideFeedStore = GuideFeedStore.getInstance();

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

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

  private gradColors(url: string): Array<[ResourceColor, number]> {
    const parts: string[] = url.split(':');
    if (parts.length < 3) {
      return [['#E5E7EB', 0.0], ['#9CA3AF', 1.0]];
    }
    return [[parts[1], 0.0], [parts[2], 1.0]];
  }

  private submit(): void {
    const content: string = this.contentInput.trim();
    if (content === '') {
      this.toast('攻略内容不能为空');
      return;
    }
    this.store.publishTextGuide(this.titleInput.trim(), content, this.selectedImages);
    this.toast('发布成功');
    router.back();
  }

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

      Scroll() {
        Column({ space: 12 }) {
          TextInput({ placeholder: '标题（选填）' })
            .height(46)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(10)
            .maxLength(30)
            .onChange((value: string) => {
              this.titleInput = value;
            })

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
