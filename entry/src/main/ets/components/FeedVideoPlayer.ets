/**
 * 攻略信息流视频播放器（攻略卡片内嵌使用）。
 *
 * 能力：
 * 1. 自动播放 + 循环播放（默认有声，可点右上角静音/取消静音；仅"激活项"自动播放，滑走的视频自动暂停）；
 * 2. 点击视频区域 播放 / 暂停，暂停时中央显示播放按钮；
 * 3. 右下角全屏按钮：进入横屏全屏播放（自定义全屏弹窗，底部带 暂停 | 进度条 | 退出全屏 控制条），
 *    退出全屏后内嵌视频从退出位置续播；
 * 4. 设备离线等场景拉流失败时展示占位提示，联网后点击可重试加载。
 *
 * 父组件通过 isActive 控制播放时机：
 * - 信息流列表：仅当前吸附停留的卡片 isActive = true；
 * - 详情页 / 预览：恒为 true。
 */
import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'FeedVideoPlayer';

/**
 * 全屏播放共享状态：内嵌播放器进入全屏前写入，全屏弹窗退出时回写，
 * 宿主据此恢复方向并让内嵌视频从退出位置续播。
 */
export class FullscreenVideoState {
  /** 视频地址 */
  url: string = '';
  /** 进入全屏时的播放位置（秒） */
  enterSeconds: number = 0;
  /** 静音状态（全屏内外保持一致） */
  muted: boolean = false;
  /** 退出全屏时的播放位置（秒） */
  exitSeconds: number = 0;
  /** 退出全屏时是否正在播放 */
  exitPlaying: boolean = false;
  /** 退出全屏回调（宿主播放器注册：恢复竖屏并续播） */
  onExited: () => void = (): void => {};
}

/** 切换窗口方向（进入全屏横屏 / 退出全屏恢复系统默认方向） */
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

/**
 * 视频全屏播放弹窗：横屏铺满窗口，底部控制条布局为
 * [暂停/继续] [进度条（可拖动跳转）] [退出全屏]。
 */
@CustomDialog
struct FullscreenVideoDialog {
  controller?: CustomDialogController;
  /** 与宿主播放器共享的状态实例 */
  state: FullscreenVideoState = new FullscreenVideoState();

  /** 是否正在播放 */
  @State playing: boolean = false;
  /** 是否静音 */
  @State muted: boolean = false;
  /** 当前播放进度（秒） */
  @State progressSeconds: number = 0;
  /** 视频总时长（秒） */
  @State durationSeconds: number = 0;
  /** 是否正在拖动进度条 */
  @State seeking: boolean = false;
  /** 拖动进度条时的预览位置（秒） */
  @State seekPreview: number = 0;

  private videoCtrl: VideoController = new VideoController();

  aboutToAppear(): void {
    this.muted = this.state.muted;
  }

  /** 播放 / 暂停切换 */
  private togglePlay(): void {
    if (this.playing) {
      this.videoCtrl.pause();
    } else {
      this.videoCtrl.start();
    }
  }

  /** 退出全屏：回写播放状态，通知宿主恢复方向并续播，最后关闭弹窗 */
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
      // 视频本体：横屏铺满、保持比例居中、循环播放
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
          // 续接进入全屏前的进度并自动播放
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

      // 底部控制条：暂停 | 进度条 | 退出全屏
      Row({ space: 12 }) {
        // 暂停 / 继续
        SymbolGlyph(this.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
          .fontSize(24)
          .fontColor(['#FFFFFF'])
          .onClick(() => {
            this.togglePlay();
          })

        // 进度条（可拖动跳转；拖动中不回写播放进度）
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
              // End / Click：跳转到目标位置并恢复进度刷新
              this.seeking = false;
              this.progressSeconds = value;
              this.videoCtrl.setCurrentTime(value);
            }
          })

        // 退出全屏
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
  /** 视频源 URL（后端接入后为业务 CDN 地址，当前为公网示例视频） */
  @Prop @Watch('onUrlChanged') videoUrl: string = '';
  /** 是否为当前"激活"项：变为 true 自动播放，变为 false 自动暂停 */
  @Prop @Watch('onActiveChanged') isActive: boolean = false;
  /** 是否正在播放（由 Video 事件回调驱动，用于播放/暂停按钮展示） */
  @State playing: boolean = false;
  /** 是否静音（默认不静音：有声播放） */
  @State muted: boolean = false;
  /** 视频是否加载失败（如设备离线无法拉流），失败时展示占位提示 */
  @State loadFailed: boolean = false;
  /** 实际播放地址：重试时通过 置空→回填 触发 Video 组件重新加载 */
  @State playSrc: string = '';

  private controller: VideoController = new VideoController();
  /** 当前播放位置（秒），进入全屏时由此续接 */
  private currentSeconds: number = 0;
  /** 全屏播放共享状态（每次进入全屏前刷新字段值，弹窗通过共享实例读取） */
  private fsState: FullscreenVideoState = new FullscreenVideoState();
  /**
   * 全屏弹窗控制器（官方模式：builder 须在字段初始化器中内联构建，
   * 自定义组件创建语法不能放进普通方法，否则方法被编译为类构造器、调用即崩溃）
   */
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

  /** 视频地址变化（列表复用）：重置播放源与失败标记 */
  private onUrlChanged(): void {
    this.playSrc = this.videoUrl;
    this.loadFailed = false;
  }

  /** 激活状态变化：进入视野播放，离开视野暂停 */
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

  /** 加载失败后重试：先置空播放源（显示加载中），延迟回填触发 Video 重新拉流 */
  private retryLoad(): void {
    this.loadFailed = false;
    this.playSrc = '';
    setTimeout(() => {
      this.playSrc = this.videoUrl;
    }, 200);
  }

  /** 手动切换播放 / 暂停 */
  private togglePlay(): void {
    if (this.playing) {
      this.controller.pause();
    } else {
      this.controller.start();
    }
  }

  /** 进入全屏：同步当前播放状态，切换横屏，打开全屏弹窗（内嵌视频暂停）；加载失败时不可用 */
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

  /** 退出全屏：恢复系统默认方向，内嵌视频从退出位置续播 */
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
      // 视频本体：无控制栏、循环（右上角可静音，右下角可进入全屏）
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
            // 视频就绪后再启动，避免 start 过早失效；首帧即激活的场景（如详情页）由此自动播放
            if (this.isActive && !this.playing) {
              this.controller.start();
            }
          })
          .onError(() => {
            // 设备离线 / 网络异常时拉流失败：展示占位提示，联网后可点击重试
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
        // 播放源置空期间（重试中）：展示加载中占位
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

      // 加载失败占位：设备离线时视频联网后才能获取，点击任意区域重试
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
        // 暂停时中央展示"播放"大按钮
        SymbolGlyph($r('sys.symbol.play_fill'))
          .fontSize(46)
          .fontColor(['#FFFFFF'])
          .opacity(0.92)
      }

      // 右上角静音切换按钮（position + markAnchor 定位到右上角）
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

      // 右下角全屏按钮：进入横屏全屏播放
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
