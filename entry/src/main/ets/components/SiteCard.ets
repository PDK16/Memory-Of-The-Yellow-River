import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { Site } from '../model/Site';
import { COLOR_CARD_BG, COLOR_TEXT_SECONDARY, COLOR_TEXT_TERTIARY, eraColor } from '../common/constants/Constants';

const TAG = 'SiteCard';

@Component
export struct SiteCard {
  @Prop site: Site = {
    id: 0, name: '', era: '', type: '', city: '',
    lng: 0, lat: 0, intro: '', archaeology: '', events: '',
    poems: '', tourism: '', images: []
  };

  build() {
    Column() {
      Row() {
        Text(this.site.era)
          .fontSize(11)
          .fontColor('#FFFFFF')
          .backgroundColor(eraColor(this.site.era))
          .borderRadius(4)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        Text(this.site.name)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 8 })
      }
      .width('100%')

      Text(`${this.site.city} · ${this.site.type}`)
        .fontSize(12)
        .fontColor(COLOR_TEXT_SECONDARY)
        .margin({ top: 4 })

      Text(this.site.intro)
        .fontSize(13)
        .fontColor(COLOR_TEXT_TERTIARY)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 6 })
    }
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .borderRadius(12)
    .backgroundColor(COLOR_CARD_BG)
    .width('100%')
    .onClick(() => {
      router.pushUrl({ url: `pages/SiteDetailPage?siteId=${this.site.id}` })
        .catch((error: BusinessError) => {
          hilog.error(0x0000, TAG, 'pushUrl failed: %{public}s', JSON.stringify(error));
        });
    })
  }
}
