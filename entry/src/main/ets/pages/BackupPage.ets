import { router } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper } from '../repository/DbHelper';
import { BackupService } from '../services/BackupService';
import { formatTime } from '../common/utils/TimeUtil';
import {
  COLOR_PRIMARY,
  COLOR_SELECTED,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'BackupPage';
const PREF_NAME = 'backup_prefs';
const KEY_LAST_PATH = 'lastPath';

@Entry
@Component
struct BackupPage {
  @State busy: boolean = false;
  @State resultMsg: string = '';
  @State lastPath: string = '';
  @State lastTime: string = '';

  aboutToAppear(): void {
    this.loadLastPath();
  }

  async loadLastPath(): Promise<void> {
    try {
      const pref: preferences.Preferences =
        await preferences.getPreferences(getContext(this), PREF_NAME);
      const value: preferences.ValueType = await pref.get(KEY_LAST_PATH, '');
      if (typeof value === 'string' && value !== '') {
        this.lastPath = value;
        const fileName: string = value.substring(value.lastIndexOf('/') + 1);
        const tsText: string = fileName.replace('backup_', '').replace('.json', '');
        const ts: number = Number(tsText);
        this.lastTime = Number.isNaN(ts) ? '' : formatTime(ts);
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'loadLastPath failed: %{public}s', JSON.stringify(error));
    }
  }

  build() {
    Column({ space: 16 }) {
      Row({ space: 12 }) {
        Button('返回')
          .fontSize(14)
          .backgroundColor(COLOR_UNSELECTED)
          .fontColor('#111827')
          .onClick(() => {
            router.back();
          })
        Text('备份与恢复')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .layoutWeight(1)
      }
      .width('100%')

      Column({ space: 6 }) {
        Text('备份范围：收藏、笔记、标签、主题及关联关系')
          .fontSize(13)
          .fontColor(COLOR_TEXT_SECONDARY)
        Text('备份文件保存在应用沙箱，可用于重装或换机恢复')
          .fontSize(13)
          .fontColor(COLOR_TEXT_TERTIARY)
      }
      .width('100%')
      .padding(14)
      .backgroundColor(COLOR_SELECTED)
      .borderRadius(12)
      .alignItems(HorizontalAlign.Start)

      if (this.lastPath !== '') {
        Column({ space: 4 }) {
          Text(`最近备份：${this.lastTime}`)
            .fontSize(13)
            .fontColor(COLOR_TEXT_SECONDARY)
          Text(this.lastPath)
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .padding(14)
        .backgroundColor('#F9FAFB')
        .borderRadius(12)
        .alignItems(HorizontalAlign.Start)
      }

      Button(this.busy ? '处理中…' : '一键备份')
        .width('100%')
        .backgroundColor(COLOR_PRIMARY)
        .enabled(!this.busy)
        .onClick(() => {
          this.doExport();
        })

      Button(this.busy ? '处理中…' : '从备份恢复')
        .width('100%')
        .backgroundColor(COLOR_UNSELECTED)
        .fontColor('#111827')
        .enabled(!this.busy && this.lastPath !== '')
        .onClick(() => {
          this.doImport();
        })

      if (this.resultMsg !== '') {
        Text(this.resultMsg)
          .fontSize(13)
          .fontColor(COLOR_PRIMARY)
      }
    }
    .padding(16)
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }

  async doExport(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.resultMsg = '';
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const backup: BackupService = new BackupService(store, getContext(this));
      const path: string = await backup.exportAll();
      this.lastPath = path;
      this.lastTime = formatTime(Date.now());
      await this.saveLastPath(path);
      this.resultMsg = '备份成功';
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'doExport failed: %{public}s', JSON.stringify(err));
      this.resultMsg = '备份失败，请重试';
    }
    this.busy = false;
  }

  async doImport(): Promise<void> {
    if (this.busy || this.lastPath === '') {
      return;
    }
    this.busy = true;
    this.resultMsg = '';
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const backup: BackupService = new BackupService(store, getContext(this));
      await backup.importAll(this.lastPath);
      this.resultMsg = '恢复成功，数据已还原';
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'doImport failed: %{public}s', JSON.stringify(err));
      this.resultMsg = '恢复失败，备份文件可能已损坏';
    }
    this.busy = false;
  }

  async saveLastPath(path: string): Promise<void> {
    try {
      const pref: preferences.Preferences =
        await preferences.getPreferences(getContext(this), PREF_NAME);
      await pref.put(KEY_LAST_PATH, path);
      await pref.flush();
    } catch (error) {
      hilog.warn(0x0000, TAG, 'saveLastPath failed: %{public}s', JSON.stringify(error));
    }
  }
}
