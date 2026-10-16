import { preferences } from '@kit.ArkData';
import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper } from '../repository/DbHelper';
import { SearchService, FilterOptions } from '../services/SearchService';
import { SiteFilters } from '../repository/SiteRepository';
import { Site } from '../model/Site';
import { SiteCard } from '../components/SiteCard';
import { FilterTabs } from '../components/FilterTabs';
import {
  COLOR_PRIMARY,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'SearchPage';
const PREF_NAME = 'search_prefs';
const KEY_HISTORY = 'history_keywords';
const MAX_HISTORY = 10;

@Entry
@Component
struct SearchPage {
  @State keyword: string = '';
  @State selectedEra: string = '';
  @State selectedType: string = '';
  @State selectedCity: string = '';
  @State options: FilterOptions = { eras: [], types: [], cities: [] };
  @State results: Site[] = [];
  @State searched: boolean = false;
  @State history: string[] = [];

  aboutToAppear(): void {
    this.loadHistory();
    this.loadOptions();
    this.runSearch();
  }

  async loadHistory(): Promise<void> {
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(getContext(this), PREF_NAME);
      const value: preferences.ValueType = await pref.get(KEY_HISTORY, '[]');
      let raw: string = '[]';
      if (typeof value === 'string') {
        raw = value;
      }
      const parsed: string[] = JSON.parse(raw) as string[];
      const cleaned: string[] = [];
      for (let i = 0; i < parsed.length && cleaned.length < MAX_HISTORY; i++) {
        if (typeof parsed[i] === 'string' && parsed[i] !== '') {
          cleaned.push(parsed[i]);
        }
      }
      this.history = cleaned;
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'loadHistory failed: %{public}s', JSON.stringify(err));
    }
  }

  async saveHistory(): Promise<void> {
    const kw: string = this.keyword.trim();
    if (kw === '') {
      return;
    }
    const updated: string[] = [kw];
    for (let i = 0; i < this.history.length && updated.length < MAX_HISTORY; i++) {
      if (this.history[i] !== kw) {
        updated.push(this.history[i]);
      }
    }
    this.history = updated;
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(getContext(this), PREF_NAME);
      await pref.put(KEY_HISTORY, JSON.stringify(updated));
      await pref.flush();
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'saveHistory failed: %{public}s', JSON.stringify(err));
    }
  }

  async clearHistory(): Promise<void> {
    this.history = [];
    try {
      const pref: preferences.Preferences = await preferences.getPreferences(getContext(this), PREF_NAME);
      await pref.delete(KEY_HISTORY);
      await pref.flush();
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'clearHistory failed: %{public}s', JSON.stringify(err));
    }
  }

  async loadOptions(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const svc: SearchService = new SearchService(store);
      this.options = await svc.getFilterOptions();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'loadOptions failed: %{public}s', JSON.stringify(err));
    }
  }

  async runSearch(): Promise<void> {
    try {
      const filters: SiteFilters = {};
      if (this.selectedEra !== '') {
        filters.era = this.selectedEra;
      }
      if (this.selectedType !== '') {
        filters.type = this.selectedType;
      }
      if (this.selectedCity !== '') {
        filters.city = this.selectedCity;
      }
      const store = await DbHelper.getRdbStore(getContext(this));
      const svc: SearchService = new SearchService(store);
      this.results = await svc.search(this.keyword, filters);
      this.searched = true;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'runSearch failed: %{public}s', JSON.stringify(err));
      this.searched = true;
    }
  }

  doSearch(): void {
    this.saveHistory();
    this.runSearch();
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
        Text('检索')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
      }
      .width('100%')

      Row({ space: 10 }) {
        TextInput({ placeholder: '搜索遗址名称 / 简介 / 考古发现', text: this.keyword })
          .layoutWeight(1)
          .height(40)
          .fontSize(14)
          .backgroundColor(COLOR_UNSELECTED)
          .borderRadius(20)
          .onChange((value: string): void => {
            this.keyword = value;
          })
          .onSubmit((enterKey: EnterKeyType, event: SubmitEvent): void => {
            this.doSearch();
          })
        Text('搜索')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(COLOR_PRIMARY)
          .onClick(() => {
            this.doSearch();
          })
      }
      .width('100%')
      .margin({ top: 12 })

      Column({ space: 6 }) {
        FilterTabs({
          tabs: this.options.eras,
          selectedValue: this.selectedEra,
          onSelected: (value: string): void => {
            this.selectedEra = value;
            this.runSearch();
          }
        })
        FilterTabs({
          tabs: this.options.types,
          selectedValue: this.selectedType,
          onSelected: (value: string): void => {
            this.selectedType = value;
            this.runSearch();
          }
        })
        FilterTabs({
          tabs: this.options.cities,
          selectedValue: this.selectedCity,
          onSelected: (value: string): void => {
            this.selectedCity = value;
            this.runSearch();
          }
        })
      }
      .width('100%')
      .margin({ top: 12 })

      if (this.history.length > 0 && this.keyword.trim() === '') {
        Row() {
          Text('搜索历史')
            .fontSize(14)
            .fontColor(COLOR_TEXT_SECONDARY)
            .layoutWeight(1)
          Text('清空')
            .fontSize(13)
            .fontColor(COLOR_TEXT_TERTIARY)
            .onClick(() => {
              this.clearHistory();
            })
        }
        .width('100%')
        .margin({ top: 16 })

        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.history, (kw: string) => {
            Text(kw)
              .fontSize(13)
              .fontColor(COLOR_TEXT_SECONDARY)
              .backgroundColor(COLOR_UNSELECTED)
              .borderRadius(14)
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .margin({ right: 8, bottom: 8 })
              .onClick(() => {
                this.keyword = kw;
                this.doSearch();
              })
          }, (kw: string) => kw)
        }
        .width('100%')
        .margin({ top: 8 })
      }

      if (this.searched && this.results.length === 0) {
        Column() {
          Text('未找到相关遗址')
            .fontSize(15)
            .fontColor(COLOR_TEXT_SECONDARY)
          Text('试试更换关键词或清除筛选条件')
            .fontSize(12)
            .fontColor(COLOR_TEXT_TERTIARY)
            .margin({ top: 6 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 10 }) {
          ForEach(this.results, (site: Site) => {
            ListItem() {
              SiteCard({ site: site })
            }
          }, (site: Site) => site.id.toString())
        }
        .width('100%')
        .layoutWeight(1)
        .margin({ top: 12 })
        .scrollBar(BarState.Off)
      }
    }
    .padding(16)
    .width('100%')
    .height('100%')
  }
}
