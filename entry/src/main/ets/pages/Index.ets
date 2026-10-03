import { router } from '@kit.ArkUI';
import { RdbSpike } from '../spike/RdbSpike';

@Entry
@Component
struct Index {
  @State spikeResult: string = 'Spike 未运行';

  build() {
    Column({ space: 12 }) {
      Text('黄河记忆 · Spike')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
      Button('运行 RDB 分布式 Spike')
        .width('100%')
        .onClick(() => {
          RdbSpike.run(getContext(this));
          this.spikeResult = 'RDB Spike 已触发，结果见 hilog (TAG=RdbSpike)';
        })
      Button('打开 Component3D 验证页')
        .width('100%')
        .onClick(() => {
          router.pushUrl({ url: 'pages/Spike3DPage' });
        })
      Text(this.spikeResult)
        .fontSize(12)
        .fontColor('#6B7280')
    }
    .padding(16)
    .width('100%')
    .height('100%')
  }
}
