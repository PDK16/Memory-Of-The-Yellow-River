import { router } from '@kit.ArkUI';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  COLOR_PRIMARY,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'DataSourcesPage';

interface DataSourceItemRaw {
  name?: string;
  kind?: string;
  host?: string;
  scope?: string;
  note?: string;
}

interface DataSourceSectionRaw {
  id?: string;
  title?: string;
  items?: DataSourceItemRaw[];
}

interface DataSourceDocRaw {
  summary?: string;
  statement?: string;
  sections?: DataSourceSectionRaw[];
}

interface DataSourceItem {
  name: string;
  kind: string;
  host: string;
  scope: string;
  note: string;
}

interface DataSourceSection {
  id: string;
  title: string;
  items: DataSourceItem[];
}

@Entry
@Component
struct DataSourcesPage {
  @State sections: DataSourceSection[] = [];
  @State summary: string = '';
  @State statement: string = '';
  @State loadFailed: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  private normalizeItem(raw: DataSourceItemRaw): DataSourceItem | null {
    if (typeof raw.name !== 'string' || raw.name === '') {
      return null;
    }
    const item: DataSourceItem = {
      name: raw.name,
      kind: typeof raw.kind === 'string' ? raw.kind : '',
      host: typeof raw.host === 'string' ? raw.host : '',
      scope: typeof raw.scope === 'string' ? raw.scope : '',
      note: typeof raw.note === 'string' ? raw.note : ''
    };
    return item;
  }

  load(): void {
    try {
      const raw: Uint8Array = getContext(this).resourceManager.getRawFileContentSync('data_sources.json');
      const text: string = util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(raw);
      const parsed: DataSourceDocRaw = JSON.parse(text) as DataSourceDocRaw;
      const result: DataSourceSection[] = [];
      if (Array.isArray(parsed.sections)) {
        for (let i = 0; i < parsed.sections.length; i++) {
          const sectionRaw: DataSourceSectionRaw = parsed.sections[i];
          if (typeof sectionRaw.id !== 'string' || typeof sectionRaw.title !== 'string') {
            continue;
          }
          const items: DataSourceItem[] = [];
          if (Array.isArray(sectionRaw.items)) {
            for (let j = 0; j < sectionRaw.items.length; j++) {
              const item: DataSourceItem | null = this.normalizeItem(sectionRaw.items[j]);
              if (item !== null) {
                items.push(item);
              }
            }
          }
          const section: DataSourceSection = {
            id: sectionRaw.id,
            title: sectionRaw.title,
            items: items
          };
          result.push(section);
        }
      }
      this.sections = result;
      this.summary = typeof parsed.summary === 'string' ? parsed.summary : '';
      this.statement = typeof parsed.statement === 'string' ? parsed.statement : '';
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'load data_sources failed: %{public}s', JSON.stringify(err));
      this.loadFailed = true;
    }
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .fontSize(14)
          .backgroundColor(COLOR_UNSELECTED)
          .fontColor('#111827')
          .onClick(() => {
            router.back();
          })
        Text('数据来源')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')

      Scroll() {
        Column() {
          if (this.loadFailed) {
            Text('来源数据加载失败，请重启应用重试')
              .fontSize(14)
              .fontColor(COLOR_TEXT_SECONDARY)
              .width('100%')
              .margin({ top: 24 })
          } else {
            if (this.summary !== '') {
              Text(this.summary)
                .fontSize(13)
                .fontColor(COLOR_TEXT_SECONDARY)
                .width('100%')
                .margin({ top: 14 })
            }
            ForEach(this.sections, (section: DataSourceSection) => {
              Text(section.title)
                .fontSize(18)
                .fontWeight(FontWeight.Medium)
                .fontColor('#111827')
                .width('100%')
                .margin({ top: 24 })
              ForEach(section.items, (item: DataSourceItem) => {
                Column({ space: 6 }) {
                  Row() {
                    Text(item.name)
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor('#111827')
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    if (item.kind !== '') {
                      Text(item.kind)
                        .fontSize(11)
                        .fontColor(COLOR_PRIMARY)
                        .backgroundColor('#F1EDFE')
                        .borderRadius(4)
                        .padding({ left: 6, right: 6, top: 2, bottom: 2 })
                        .margin({ left: 8 })
                    }
                  }
                  .width('100%')
                  if (item.host !== '') {
                    Text(item.host)
                      .fontSize(12)
                      .fontColor(COLOR_PRIMARY)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                  }
                  if (item.scope !== '') {
                    Text(`覆盖：${item.scope}`)
                      .fontSize(12)
                      .fontColor(COLOR_TEXT_SECONDARY)
                      .width('100%')
                  }
                  if (item.note !== '') {
                    Text(item.note)
                      .fontSize(11)
                      .fontColor(COLOR_TEXT_TERTIARY)
                      .width('100%')
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .padding(14)
                .borderRadius(12)
                .backgroundColor('#F9FAFB')
                .width('100%')
                .margin({ top: 10 })
              }, (item: DataSourceItem) => section.id + '_' + item.name)
            }, (section: DataSourceSection) => section.id)
            if (this.statement !== '') {
              Text(this.statement)
                .fontSize(11)
                .fontColor(COLOR_TEXT_TERTIARY)
                .width('100%')
                .margin({ top: 20 })
                .padding({ bottom: 8 })
            }
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .margin({ top: 4 })
      .scrollBar(BarState.Off)
    }
    .padding(16)
    .width('100%')
    .height('100%')
  }
}
