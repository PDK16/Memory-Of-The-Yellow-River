import { COLOR_PRIMARY, COLOR_SELECTED, COLOR_TEXT_SECONDARY, COLOR_UNSELECTED } from '../common/constants/Constants';

@Component
export struct FilterTabs {
  @Prop tabs: string[] = [];
  @Prop selectedValue: string = '';
  onSelected: (value: string) => void = () => {
  };

  build() {
    Scroll() {
      Row({ space: 8 }) {
        Text('全部')
          .fontSize(14)
          .fontColor(this.selectedValue === '' ? COLOR_PRIMARY : COLOR_TEXT_SECONDARY)
          .backgroundColor(this.selectedValue === '' ? COLOR_SELECTED : COLOR_UNSELECTED)
          .borderRadius(16)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .onClick(() => {
            this.onSelected('');
          })
        ForEach(this.tabs, (tab: string) => {
          Text(tab)
            .fontSize(14)
            .fontColor(this.selectedValue === tab ? COLOR_PRIMARY : COLOR_TEXT_SECONDARY)
            .backgroundColor(this.selectedValue === tab ? COLOR_SELECTED : COLOR_UNSELECTED)
            .borderRadius(16)
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .onClick(() => {
              this.onSelected(tab);
            })
        }, (tab: string) => tab)
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }
}
