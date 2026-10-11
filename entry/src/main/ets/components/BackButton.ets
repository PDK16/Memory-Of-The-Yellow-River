import { router } from '@kit.ArkUI';
import { COLOR_TEXT_PRIMARY } from '../common/constants/Constants';

@Component
export struct BackButton {
  onBack: () => void = (): void => {
  };

  build() {
    Text('←')
      .fontSize(22)
      .fontColor(COLOR_TEXT_PRIMARY)
      .onClick(() => {
        this.onBack();
        router.back();
      })
  }
}
