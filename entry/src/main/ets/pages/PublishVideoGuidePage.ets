import { router } from '@kit.ArkUI';
import {
  GuideFeedStore,
  MOCK_ALBUM_VIDEOS,
  MockAlbumVideo
} from '../services/GuideFeedStore';
import {
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';
import { FeedVideoPlayer } from '../components/FeedVideoPlayer';

const MAX_TITLE_LENGTH: number = 30;
const MAX_DESC_LENGTH: number = 500;

@Entry
@Component
struct PublishVideoGuidePage {
  @State selectedVideoName: string = '';
  @State selectedVideoUrl: string = '';
  @State selectedDuration: string = '';
  @State titleInput: string = '';
  @State descInput: string = '';

  private store: GuideFeedStore = GuideFeedStore.getInstance();

  private toast(msg: string): void {
    this.getUIContext().getPromptAction().showToast({ message: msg, duration: 2000 });
  }

  private pickVideo(video: MockAlbumVideo): void {
    this.selectedVideoName = video.name;
    this.selectedVideoUrl = video.url;
    this.selectedDuration = video.durationText;
  }

  private submit(): void {
    if (this.selectedVideoUrl === '') {
      this.toast('请先从相册选择视频');
      return;
    }
    const title: string = this.titleInput.trim();
    if (title === '') {
      this.toast('请填写视频标题');
      return;
    }
    this.store.publishVideoGuide(title, this.descInput.trim(), this.selectedVideoUrl);
    this.toast('发布成功');
    router.back();
  }

  @Builder
  albumVideoCell(video: MockAlbumVideo) {
    Column({ space: 6 }) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height(64)
          .borderRadius(8)
          .linearGradient({ angle: 135, colors: [['#334155', 0.0], ['#0F172A', 1.0]] })
        SymbolGlyph($r('sys.symbol.play_fill'))
          .fontSize(26)
          .fontColor(['#FFFFFF'])
          .opacity(0.9)
      }
      .width('100%')
      Text(video.name)
        .fontSize(11)
        .fontColor(COLOR_TEXT_SECONDARY)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Text(`时长 ${video.durationText}`)
        .fontSize(10)
        .fontColor(COLOR_TEXT_TERTIARY)
        .width('100%')
    }
    .width('100%')
    .padding(10)
    .borderRadius(10)
    .backgroundColor('#FFFFFF')
    .border({
      width: this.selectedVideoUrl === video.url ? 2 : 1,
      color: this.selectedVideoUrl === video.url ? '#111827' : '#E5E7EB'
    })
    .onClick(() => {
      this.pickVideo(video);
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
        Text('上传视频攻略')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')

      Scroll() {
        Column({ space: 12 }) {
          Text('从相册选择视频（模拟相册，单选）')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
            .width('100%')
          Row({ space: 10 }) {
            ForEach(MOCK_ALBUM_VIDEOS, (video: MockAlbumVideo) => {
              this.albumVideoCell(video)
            }, (video: MockAlbumVideo) => video.url)
          }
          .width('100%')

          if (this.selectedVideoUrl !== '') {
            Column({ space: 6 }) {
              Text(`已选：${this.selectedVideoName}（${this.selectedDuration}）`)
                .fontSize(12)
                .fontColor(COLOR_TEXT_SECONDARY)
                .width('100%')
              FeedVideoPlayer({
                videoUrl: this.selectedVideoUrl,
                isActive: false
              })
              Text('点击上方播放器可预览视频')
                .fontSize(11)
                .fontColor(COLOR_TEXT_TERTIARY)
                .width('100%')
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ top: 2 })
          }

          TextInput({ placeholder: '视频标题（必填）' })
            .height(46)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(10)
            .maxLength(MAX_TITLE_LENGTH)
            .onChange((value: string) => {
              this.titleInput = value;
            })

          TextArea({ placeholder: '补充视频文字描述，讲讲这段黄河之旅…', text: this.descInput })
            .height(120)
            .fontSize(14)
            .backgroundColor('#FFFFFF')
            .borderRadius(10)
            .maxLength(MAX_DESC_LENGTH)
            .alignSelf(ItemAlign.Start)
            .onChange((value: string) => {
              this.descInput = value;
            })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ top: 6, bottom: 8 })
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
