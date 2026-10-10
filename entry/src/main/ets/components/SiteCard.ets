import { Site } from '../model/Site';
import { COLOR_CARD_BG, COLOR_TEXT_SECONDARY, COLOR_TEXT_TERTIARY, eraColor } from '../common/constants/Constants';
import { RouteUtil } from '../common/utils/RouteUtil';

@Component
export struct SiteCard {
  @Prop site: Site = {
    id: 0, name: '', era: '', type: '', city: '',
    lng: 0, lat: 0, intro: '', archaeology: '', events: '',
    poems: '', poemList: [], tourism: '', images: []
  };

  remoteThumb(): string {
    if (this.site.images.length > 0 && this.site.images[0].startsWith('https://')) {
      return this.site.images[0];
    }
    return '';
  }

  build() {
    Column() {
      if (this.remoteThumb() !== '') {
        Image(this.remoteThumb())
          .width('100%')
          .height(130)
          .objectFit(ImageFit.Cover)
          .borderRadius(12)
          .margin({ bottom: 8 })
          .alt($r('app.media.startIcon'))
      }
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
      RouteUtil.goSiteDetail(this.site.id);
    })
  }
}
