import { COLOR_TEXT_SECONDARY } from '../common/constants/Constants';

@Component
export struct CollapseSection {
  @Prop title: string = '';
  @Prop expanded: boolean = false;
  onToggle: () => void = () => {
  };
  @BuilderParam content: () => void = this.empty;

  @Builder
  empty() {
    Column() {
    }
  }

  build() {
    Column() {
      Row() {
        Text(this.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
          .layoutWeight(1)
        Text('∨')
          .fontSize(14)
          .fontColor(COLOR_TEXT_SECONDARY)
          .rotate({ angle: this.expanded ? 180 : 0 })
      }
      .width('100%')
      .padding({ top: 12, bottom: 10 })
      .onClick(() => {
        this.onToggle();
      })

      if (this.expanded) {
        Column() {
          this.content()
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .padding({ bottom: 12 })
      }
    }
    .width('100%')
    .borderRadius(12)
    .backgroundColor('#F9FAFB')
    .padding({ left: 14, right: 14 })
    .margin({ bottom: 10 })
  }
}
