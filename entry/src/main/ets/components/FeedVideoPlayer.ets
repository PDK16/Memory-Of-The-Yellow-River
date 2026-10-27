import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'FeedVideoPlayer';

export class FullscreenVideoState {
  url: string = '';
  enterSeconds: number = 0;
  muted: boolean = false;
  exitSeconds: number = 0;
  exitPlaying: boolean = false;
  onExited: () => void = (): void => {};
}

function setWindowOrientation(context: common.UIAbilityContext, orientation: window.Orientation): void {
  try {
    const win: window.Window = context.windowStage.getMainWindowSync();
    win.setPreferredOrientation(orientation)
      .catch((error: BusinessError) => {
        hilog.warn(0x0000, TAG, 'setPreferredOrientation failed: %{public}s', JSON.stringify(error));
      });
  } catch (error) {
    const err = error as BusinessError;
    hilog.warn(0x0000, TAG, 'switch orientation failed: %{public}s', JSON.stringify(err));
  }
}

@CustomDialog
struct FullscreenVideoDialog {
  controller?: CustomDialogController;
  state: FullscreenVideoState = new FullscreenVideoState();

  @State playing: boolean = false;
  @State muted: boolean = false;
  @State progressSeconds: number = 0;
  @State durationSeconds: number = 0;
  @State seeking: boolean = false;
  @State seekPreview: number = 0;

  private videoCtrl: VideoController = new VideoController();

  aboutToAppear(): void {
    this.muted = this.state.muted;
  }

  private togglePlay(): void {
    if (this.playing) {
      this.videoCtrl.pause();
    } else {
      this.videoCtrl.start();
    }
  }

  private exitFullscreen(): void {
    this.state.exitSeconds = this.seeking ? this.seekPreview : this.progressSeconds;
    this.state.exitPlaying = this.playing;
    this.state.muted = this.muted;
    this.videoCtrl.pause();
    if (this.controller) {
      this.controller.close();
    }
    this.state.onExited();
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Video({
        src: this.state.url,
        controller: this.videoCtrl
      })
        .width('100%')
        .height('100%')
        .autoPlay(false)
        .muted(this.muted)
        .loop(true)
        .controls(false)
        .objectFit(ImageFit.Contain)
        .backgroundColor('#000000')
        .onPrepared((info: PreparedInfo) => {
          this.durationSeconds = info.duration > 0 ? info.duration : 1;
          this.videoCtrl.setCurrentTime(this.state.enterSeconds);
          this.videoCtrl.start();
        })
        .onStart(() => {
          this.playing = true;
        })
        .onPause(() => {
          this.playing = false;
        })
        .onFinish(() => {
          this.playing = false;
        })
        .onUpdate((info: PlaybackInfo) => {
          if (!this.seeking) {
            this.progressSeconds = info.time;
          }
        })

      Row({ space: 12 }) {
        SymbolGlyph(this.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
          .fontSize(24)
          .fontColor(['#FFFFFF'])
          .onClick(() => {
            this.togglePlay();
          })

        Slider({
          value: this.seeking ? this.seekPreview : this.progressSeconds,
          min: 0,
          max: this.durationSeconds > 0 ? this.durationSeconds : 1,
          step: 1,
          style: SliderStyle.InSet
        })
          .layoutWeight(1)
          .selectedColor('#FFFFFF')
          .trackColor('#66FFFFFF')
          .blockColor('#FFFFFF')
          .trackThickness(3)
          .blockSize({ width: 12, height: 12 })
          .onChange((value: number, mode: SliderChangeMode) => {
            if (mode === SliderChangeMode.Begin) {
              this.seeking = true;
              this.seekPreview = value;
            } else if (mode === SliderChangeMode.Moving) {
              this.seekPreview = value;
            } else {
              this.seeking = false;
              this.progressSeconds = value;
              this.videoCtrl.setCurrentTime(value);
            }
          })

        SymbolGlyph($r('sys.symbol.arrow_down_right_and_arrow_up_left'))
          .fontSize(22)
          .fontColor(['#FFFFFF'])
          .onClick(() => {
            this.exitFullscreen();
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 12, bottom: 18 })
      .backgroundColor('#66000000')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#000000')
    .expandSafeArea()
  }
}

@Component
export struct FeedVideoPlayer {
  @Prop @Watch('onUrlChanged') videoUrl: string = '';
  @Prop @Watch('onActiveChanged') isActive: boolean = false;
  @State playing: boolean = false;
  @State muted: boolean = false;
  @State loadFailed: boolean = false;
  @State playSrc: string = '';

  private controller: VideoController = new VideoController();
  private currentSeconds: number = 0;
  private fsState: FullscreenVideoState = new FullscreenVideoState();
  private fullscreenDialog: CustomDialogController = new CustomDialogController({
    builder: FullscreenVideoDialog({ state: this.fsState }),
    alignment: DialogAlignment.Center,
    isModal: true,
    autoCancel: false,
    width: '100%',
    height: '100%',
    backgroundColor: '#000000',
    cornerRadius: 0
  });

  aboutToAppear(): void {
    this.playSrc = this.videoUrl;
  }

  private onUrlChanged(): void {
    this.playSrc = this.videoUrl;
    this.loadFailed = false;
  }

  private onActiveChanged(): void {
    if (this.loadFailed) {
      return;
    }
    if (this.isActive) {
      this.controller.start();
    } else {
      this.controller.pause();
    }
  }

  private retryLoad(): void {
    this.loadFailed = false;
    this.playSrc = '';
    setTimeout(() => {
      this.playSrc = this.videoUrl;
    }, 200);
  }

  private togglePlay(): void {
    if (this.playing) {
      this.controller.pause();
    } else {
      this.controller.start();
    }
  }

  private enterFullscreen(): void {
    if (this.loadFailed) {
      return;
    }
    this.fsState.url = this.playSrc;
    this.fsState.enterSeconds = this.currentSeconds;
    this.fsState.muted = this.muted;
    this.fsState.onExited = (): void => {
      this.onFullscreenExited();
    };
    this.controller.pause();
    setWindowOrientation(getContext(this) as common.UIAbilityContext, window.Orientation.LANDSCAPE);
    this.fullscreenDialog.open();
  }

  private onFullscreenExited(): void {
    setWindowOrientation(getContext(this) as common.UIAbilityContext, window.Orientation.UNSPECIFIED);
    this.muted = this.fsState.muted;
    this.controller.setCurrentTime(this.fsState.exitSeconds);
    if (this.fsState.exitPlaying) {
      this.controller.start();
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.playSrc !== '') {
        Video({
          src: this.playSrc,
          controller: this.controller
        })
          .width('100%')
          .height('100%')
          .autoPlay(false)
          .muted(this.muted)
          .loop(true)
          .controls(false)
          .objectFit(ImageFit.Contain)
          .backgroundColor('#000000')
          .onPrepared(() => {
            if (this.isActive && !this.playing) {
              this.controller.start();
            }
          })
          .onError(() => {
            this.loadFailed = true;
            this.playing = false;
          })
          .onStart(() => {
            this.playing = true;
          })
          .onPause(() => {
            this.playing = false;
          })
          .onFinish(() => {
            this.playing = false;
          })
          .onUpdate((info: PlaybackInfo) => {
            this.currentSeconds = info.time;
          })
      } else {
        Column({ space: 8 }) {
          LoadingProgress()
            .width(28)
            .height(28)
            .color('#FFFFFF')
          Text('视频加载中…')
            .fontSize(11)
            .fontColor('#FFFFFF')
            .opacity(0.8)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#000000')
      }

      if (this.loadFailed) {
        Column({ space: 8 }) {
          Text('视频暂无法加载')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
          Text('当前网络不可用，联网后点击重试')
            .fontSize(11)
            .fontColor('#FFFFFF')
            .opacity(0.75)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#99000000')
        .onClick(() => {
          this.retryLoad();
        })
      } else if (!this.playing) {
        SymbolGlyph($r('sys.symbol.play_fill'))
          .fontSize(46)
          .fontColor(['#FFFFFF'])
          .opacity(0.92)
      }

      SymbolGlyph(this.muted ? $r('sys.symbol.speaker_slash') : $r('sys.symbol.speaker_fill'))
        .fontSize(16)
        .fontColor(['#FFFFFF'])
        .padding(7)
        .backgroundColor('#66000000')
        .borderRadius(999)
        .position({ x: '100%', y: 0 })
        .markAnchor({ x: '100%', y: 0 })
        .offset({ x: -10, y: 10 })
        .onClick(() => {
          this.muted = !this.muted;
        })

      SymbolGlyph($r('sys.symbol.fullscreen'))
        .fontSize(16)
        .fontColor(['#FFFFFF'])
        .padding(7)
        .backgroundColor('#66000000')
        .borderRadius(999)
        .position({ x: '100%', y: '100%' })
        .markAnchor({ x: '100%', y: '100%' })
        .offset({ x: -10, y: -10 })
        .onClick(() => {
          this.enterFullscreen();
        })
    }
    .width('100%')
    .height(210)
    .borderRadius(12)
    .clip(true)
    .onClick(() => {
      this.togglePlay();
    })
  }
}
