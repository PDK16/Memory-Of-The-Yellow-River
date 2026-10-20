import { router } from '@kit.ArkUI';
import { COLOR_UNSELECTED } from '../common/constants/Constants';

@Component
export struct BackButton {
  onBack: () => void = (): void => {
  };

  build() {
    Button('返回')
      .fontSize(14)
      .backgroundColor(COLOR_UNSELECTED)
      .fontColor('#111827')
      .onClick(() => {
        this.onBack();
        router.back();
      })
  }
}
