import { Scene } from '@kit.ArkGraphics3D';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'Spike3DPage';

@Entry
@Component
struct Spike3DPage {
  @State loadResult: string = 'loading glb...';

  aboutToAppear(): void {
    Scene.load($rawfile('spike/spike_triangle.glb'))
      .then((scene: Scene) => {
        this.loadResult = 'Scene.load OK（glb 解析成功）';
        hilog.info(0x0000, TAG, 'spike: Scene.load OK');
      })
      .catch((err: BusinessError) => {
        this.loadResult = 'Scene.load FAILED: code=' + err.code + ' msg=' + err.message;
        hilog.error(0x0000, TAG, 'spike: Scene.load failed, code=%{public}d msg=%{public}s', err.code, err.message);
      });
  }

  build() {
    Column({ space: 12 }) {
      Text('Component3D Spike')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
      Text(this.loadResult)
        .fontSize(13)
        .fontColor('#6B7280')
      Component3D({ scene: $rawfile('spike/spike_triangle.glb') })
        .width('100%')
        .height(360)
        .renderWidth('100%')
        .renderHeight('100%')
    }
    .padding(16)
    .width('100%')
    .height('100%')
  }
}
