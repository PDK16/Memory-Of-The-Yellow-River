/**
 * 信息流视频播放器（攻略卡片内嵌使用）。
 *
 * 能力：
 * 1. 静音自动播放 + 循环播放（抖音式刷屏体验，仅"激活项"自动播放，滑走的视频自动暂停）；
 * 2. 点击视频区域 播放 / 暂停，暂停时中央显示播放按钮；
 * 3. 右上角静音 / 取消静音切换。
 *
 * 父组件通过 isActive 控制播放时机：
 * - 信息流列表：仅当前吸附停留的卡片 isActive = true；
 * - 详情页 / 预览：恒为 true。
 */
@Component
export struct FeedVideoPlayer {
  /** 视频源 URL（后端接入后为业务 CDN 地址，当前为公网示例视频） */
  @Prop videoUrl: string = '';
  /** 是否为当前"激活"项：变为 true 自动播放，变为 false 自动暂停 */
  @Prop @Watch('onActiveChanged') isActive: boolean = false;
  /** 是否正在播放（由 Video 事件回调驱动，用于播放/暂停按钮展示） */
  @State playing: boolean = false;
  /** 是否静音（默认静音自动播放） */
  @State muted: boolean = true;

  private controller: VideoController = new VideoController();

  /** 激活状态变化：进入视野播放，离开视野暂停 */
  private onActiveChanged(): void {
    if (this.isActive) {
      this.controller.start();
    } else {
      this.controller.pause();
    }
  }

  /** 手动切换播放 / 暂停 */
  private togglePlay(): void {
    if (this.playing) {
      this.controller.pause();
    } else {
      this.controller.start();
    }
  }

  build() {
    Stack({ alignContent: Alignment.TopEnd }) {
      // 视频本体：无控制栏、循环、静音（可通过右上角按钮取消静音）
      Video({
        src: this.videoUrl,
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
        .onStart(() => {
          this.playing = true;
        })
        .onPause(() => {
          this.playing = false;
        })
        .onFinish(() => {
          this.playing = false;
        })

      // 暂停时中央展示"播放"大按钮
      if (!this.playing) {
        SymbolGlyph($r('sys.symbol.play_fill'))
          .fontSize(46)
          .fontColor(['#FFFFFF'])
          .opacity(0.92)
      }

      // 右上角静音切换按钮
      SymbolGlyph(this.muted ? $r('sys.symbol.speaker_slash') : $r('sys.symbol.speaker_fill'))
        .fontSize(16)
        .fontColor(['#FFFFFF'])
        .padding(7)
        .backgroundColor('#66000000')
        .borderRadius(999)
        .margin(10)
        .onClick(() => {
          this.muted = !this.muted;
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
