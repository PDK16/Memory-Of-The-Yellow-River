import { router } from '@kit.ArkUI';
import {
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY
} from '../common/constants/Constants';

@Entry
@Component
struct NotificationDetailPage {
  @State titleText: string = '';
  @State contentText: string = '';
  @State publishTime: string = '';

  aboutToAppear(): void {
    const params: Object | undefined = router.getParams();
    if (params === undefined || params === null) {
      return;
    }
    const record: Record<string, Object> = params as Record<string, Object>;
    const rawTitle: Object | undefined = record['title'];
    if (typeof rawTitle === 'string') {
      this.titleText = rawTitle;
    }
    const rawContent: Object | undefined = record['content'];
    if (typeof rawContent === 'string') {
      this.contentText = rawContent;
    }
    const rawTime: Object | undefined = record['publishAt'];
    if (typeof rawTime === 'string') {
      this.publishTime = rawTime;
    }
  }

  private displayTime(): string {
    return this.publishTime.length >= 16 ? this.publishTime.substring(0, 16) : this.publishTime;
  }

  build() {
    Column() {
      // ===== 顶栏：返回 + 标题 =====
      Row() {
        Text('←')
          .fontSize(22)
          .fontColor('#111827')
          .onClick(() => {
            router.back();
          })
        Text('通知详情')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16 })

      Scroll() {
        Column() {
          // ===== 消息标题：加粗放大，顶格显示 =====
          Text(this.titleText)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor('#111827')
            .lineHeight(30)
            .width('100%')
            .margin({ top: 16 })
          if (this.publishTime !== '') {
            Text(this.displayTime())
              .fontSize(12)
              .fontColor(COLOR_TEXT_TERTIARY)
              .width('100%')
              .margin({ top: 8 })
          }
          // ===== 消息内容：标题下方显示 =====
          Text(this.contentText)
            .fontSize(15)
            .fontColor(COLOR_TEXT_SECONDARY)
            .lineHeight(26)
            .width('100%')
            .margin({ top: 16 })
          if (this.contentText === '') {
            Text('暂无内容')
              .fontSize(14)
              .fontColor(COLOR_TEXT_TERTIARY)
              .width('100%')
              .margin({ top: 12 })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 16 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
  }
}
