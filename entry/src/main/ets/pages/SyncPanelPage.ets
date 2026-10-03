import { router } from '@kit.ArkUI';

@Entry
@Component
struct SyncPanelPage {
  build() {
    Column({ space: 16 }) {
      Text('分布式同步面板')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor('#111827')
      Text('建设中，即将上线')
        .fontSize(14)
        .fontColor('#6B7280')
      Button('返回')
        .backgroundColor('#8B5CF6')
        .onClick(() => {
          router.back();
        })
    }
    .justifyContent(FlexAlign.Center)
    .width('100%')
    .height('100%')
  }
}
