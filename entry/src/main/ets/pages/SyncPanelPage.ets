import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper, SyncHolder } from '../repository/DbHelper';
import { SyncService } from '../services/SyncService';
import { DevSyncMock } from '../common/DevSyncMock';
import { formatTime } from '../common/utils/TimeUtil';
import { AuthService } from '../services/AuthService';
import { OssAssetService, OssUploadProgress } from '../services/OssAssetService';
import {
  COLOR_PRIMARY,
  COLOR_SELECTED,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'SyncPanelPage';

@Entry
@Component
struct SyncPanelPage {
  @State mockEnabled: boolean = false;
  @State deviceCount: number = 0;
  @State pendingCount: number = 0;
  @State conflictCount: number = 0;
  @State lastSyncText: string = '尚未同步';
  @State syncing: boolean = false;
  @State ossUploading: boolean = false;
  @State ossDone: number = 0;
  @State ossTotal: number = 0;
  @State ossStatusText: string = '';
  private syncSvc: SyncService | undefined = undefined;
  private ossSvc: OssAssetService = new OssAssetService();

  aboutToAppear(): void {
    this.initSvc();
  }

  async initSvc(): Promise<void> {
    try {
      const svc: SyncService = await SyncHolder.get(getContext(this));
      svc.onNoteChanged((): void => {
        this.refresh();
      });
      this.syncSvc = svc;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'initSvc failed: %{public}s', JSON.stringify(err));
    }
    DevSyncMock.onDataChange((): void => {
      this.refresh();
    });
    this.refresh();
  }

  refresh(): void {
    this.mockEnabled = DevSyncMock.isEnabled();
    if (this.mockEnabled) {
      this.deviceCount = 1;
      this.pendingCount = DevSyncMock.pendingCount();
      return;
    }
    const svc: SyncService | undefined = this.syncSvc;
    if (svc === undefined) {
      return;
    }
    const status = svc.getSyncStatus();
    this.deviceCount = status.deviceList.length;
    this.pendingCount = status.pendingCount;
    this.conflictCount = status.conflictCount;
    this.lastSyncText = status.lastSyncTime > 0 ? formatTime(status.lastSyncTime) : '尚未同步';
  }

  async doSync(): Promise<void> {
    if (this.syncing) {
      return;
    }
    this.syncing = true;
    try {
      if (this.mockEnabled) {
        DevSyncMock.simulateSyncDone();
        this.lastSyncText = formatTime(Date.now());
      } else {
        const svc: SyncService | undefined = this.syncSvc;
        if (svc !== undefined) {
          await svc.pushPull();
        }
      }
      this.refresh();
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'doSync failed: %{public}s', JSON.stringify(err));
    }
    this.syncing = false;
  }

  async doOssUpload(): Promise<void> {
    if (this.ossUploading) {
      return;
    }
    try {
      const authSvc: AuthService = new AuthService();
      const saved = await authSvc.loadSaved(getContext(this));
      if (saved === undefined) {
        this.ossStatusText = '请先在“我的”页面登录云端账号';
        return;
      }
      this.ossUploading = true;
      this.ossStatusText = '准备上传…';
      this.ossDone = 0;
      this.ossTotal = 0;
      const summary = await this.ossSvc.upgradeSiteImages(getContext(this), saved.token,
        (progress: OssUploadProgress) => {
          this.ossDone = progress.done;
          this.ossTotal = progress.total;
          this.ossStatusText =
            `上传中 ${progress.done}/${progress.total}（成功 ${progress.uploaded}，跳过 ${progress.skipped}，失败 ${progress.failed}）`;
        });
      this.ossStatusText =
        `完成：成功 ${summary.uploaded}，跳过 ${summary.skipped}，失败 ${summary.failed}`;
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'doOssUpload failed: %{public}s', JSON.stringify(err));
      this.ossStatusText = `上传失败：${err.message ?? '未知错误'}`;
    }
    this.ossUploading = false;
  }

  @Builder
  statCard(label: string, value: string) {
    Column({ space: 6 }) {
      Text(value)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(COLOR_PRIMARY)
      Text(label)
        .fontSize(12)
        .fontColor(COLOR_TEXT_SECONDARY)
    }
    .layoutWeight(1)
    .padding(14)
    .backgroundColor(COLOR_SELECTED)
    .borderRadius(12)
    .alignItems(HorizontalAlign.Center)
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
        Text('分布式同步面板')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .layoutWeight(1)
      }
      .width('100%')

      Row({ space: 10 }) {
        Column({ space: 4 }) {
          Text('演示模式')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
          Text('无第二台设备时，用演示模式模拟远端修改')
            .fontSize(12)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.mockEnabled })
          .selectedColor('#D97706')
          .onChange((isOn: boolean) => {
            if (isOn) {
              DevSyncMock.enable();
            } else {
              DevSyncMock.clear();
            }
            this.refresh();
          })
      }
      .width('100%')
      .padding(14)
      .backgroundColor('#F9FAFB')
      .borderRadius(12)

      Row({ space: 10 }) {
        this.statCard('在线设备', this.deviceCount.toString())
        this.statCard('待同步', this.pendingCount.toString())
        this.statCard('冲突', this.conflictCount.toString())
      }
      .width('100%')

      Column({ space: 8 }) {
        Text(`最后同步：${this.lastSyncText}`)
          .fontSize(13)
          .fontColor(COLOR_TEXT_SECONDARY)
        Progress({ value: this.pendingCount, total: Math.max(this.pendingCount, 5) })
          .color(COLOR_PRIMARY)
          .width('100%')
      }
      .width('100%')
      .padding(14)
      .backgroundColor('#F9FAFB')
      .borderRadius(12)

      if (this.mockEnabled) {
        Button('模拟远端修改')
          .width('100%')
          .backgroundColor('#D97706')
          .onClick(() => {
            DevSyncMock.simulateChange();
          })
      }

      Button(this.syncing ? '同步中…' : '立即同步')
        .width('100%')
        .backgroundColor(COLOR_PRIMARY)
        .enabled(!this.syncing)
        .onClick(() => {
          this.doSync();
        })

      Column({ space: 8 }) {
        Text('图片资源上云（OSS）')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
        Text('把内置站点图片经服务器签名后直传阿里云 OSS，https 链接写回本地数据库')
          .fontSize(12)
          .fontColor(COLOR_TEXT_TERTIARY)
        if (this.ossTotal > 0) {
          Progress({ value: this.ossDone, total: Math.max(this.ossTotal, 1) })
            .color(COLOR_PRIMARY)
            .width('100%')
        }
        if (this.ossStatusText !== '') {
          Text(this.ossStatusText)
            .fontSize(12)
            .fontColor(COLOR_TEXT_SECONDARY)
        }
        Button(this.ossUploading ? '上传中…' : '上传图片到 OSS')
          .width('100%')
          .backgroundColor('#D97706')
          .enabled(!this.ossUploading)
          .onClick(() => {
            this.doOssUpload();
          })
      }
      .width('100%')
      .padding(14)
      .backgroundColor('#F9FAFB')
      .borderRadius(12)
    }
    .padding(16)
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
