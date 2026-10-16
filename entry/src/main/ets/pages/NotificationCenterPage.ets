import { router } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  CloudBizService,
  AnnouncementInfo,
  DEFAULT_ANNOUNCEMENTS
} from '../services/CloudBizService';
import {
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY
} from '../common/constants/Constants';

const TAG = 'NotificationCenterPage';
const PREF_STORE = 'notification_center';
const KEY_DELETED = 'deleted_ids';
const COLOR_DANGER = '#DC2626';

@Entry
@Component
struct NotificationCenterPage {
  @State notifications: AnnouncementInfo[] = [];
  @State loading: boolean = true;
  private deletedIds: number[] = [];
  private cloudSvc: CloudBizService = new CloudBizService();

  aboutToAppear(): void {
    this.loadAll();
  }

  private async loadDeletedIds(): Promise<void> {
    try {
      const pref: preferences.Preferences =
        await preferences.getPreferences(getContext(this), PREF_STORE);
      const value: preferences.ValueType = await pref.get(KEY_DELETED, '[]');
      let raw: string = '[]';
      if (typeof value === 'string') {
        raw = value;
      }
      const parsed: number[] = JSON.parse(raw) as number[];
      const cleaned: number[] = [];
      for (let i = 0; i < parsed.length; i++) {
        if (typeof parsed[i] === 'number') {
          cleaned.push(parsed[i]);
        }
      }
      this.deletedIds = cleaned;
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'loadDeletedIds failed: %{public}s', JSON.stringify(err));
    }
  }

  private async persistDeletedIds(): Promise<void> {
    try {
      const pref: preferences.Preferences =
        await preferences.getPreferences(getContext(this), PREF_STORE);
      await pref.put(KEY_DELETED, JSON.stringify(this.deletedIds));
      await pref.flush();
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'persistDeletedIds failed: %{public}s', JSON.stringify(err));
    }
  }

  private async loadAll(): Promise<void> {
    await this.loadDeletedIds();
    try {
      const list: AnnouncementInfo[] = await this.cloudSvc.fetchAnnouncements();
      if (list.length > 0) {
        this.notifications = this.filterDeleted(this.sortByTimeDesc(list));
      } else {
        this.notifications = this.filterDeleted(this.sortByTimeDesc(DEFAULT_ANNOUNCEMENTS));
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'loadNotifications failed: %{public}s', JSON.stringify(error));
      this.notifications = this.filterDeleted(this.sortByTimeDesc(DEFAULT_ANNOUNCEMENTS));
    }
    this.loading = false;
  }

  private sortByTimeDesc(list: AnnouncementInfo[]): AnnouncementInfo[] {
    const sorted: AnnouncementInfo[] = list.slice(0, list.length);
    sorted.sort((a: AnnouncementInfo, b: AnnouncementInfo): number => {
      return a.publishAt < b.publishAt ? 1 : (a.publishAt > b.publishAt ? -1 : 0);
    });
    return sorted;
  }

  private filterDeleted(list: AnnouncementInfo[]): AnnouncementInfo[] {
    const kept: AnnouncementInfo[] = [];
    for (let i = 0; i < list.length; i++) {
      if (this.deletedIds.indexOf(list[i].id) < 0) {
        kept.push(list[i]);
      }
    }
    return kept;
  }

  private isDeleted(id: number): boolean {
    return this.deletedIds.indexOf(id) >= 0;
  }

  private deleteNotification(item: AnnouncementInfo): void {
    if (this.isDeleted(item.id)) {
      return;
    }
    this.deletedIds.push(item.id);
    this.notifications = this.filterDeleted(this.notifications);
    this.persistDeletedIds();
  }

  private clearAllNotifications(): void {
    for (let i = 0; i < this.notifications.length; i++) {
      const id: number = this.notifications[i].id;
      if (!this.isDeleted(id)) {
        this.deletedIds.push(id);
      }
    }
    this.notifications = [];
    this.persistDeletedIds();
  }

  private confirmClearAll(): void {
    AlertDialog.show({
      title: '清空所有消息',
      message: '确定要清空所有通知消息吗？',
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '清空',
        fontColor: COLOR_DANGER,
        action: () => {
          this.clearAllNotifications();
        }
      },
      cancel: () => {
      }
    });
  }

  private goDetail(item: AnnouncementInfo): void {
    const params: Record<string, Object> = {
      'title': item.title,
      'content': item.content,
      'publishAt': item.publishAt
    };
    router.pushUrl({ url: 'pages/NotificationDetailPage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'goDetail failed: %{public}s', JSON.stringify(error));
      });
  }

  private displayTime(item: AnnouncementInfo): string {
    return item.publishAt.length >= 16 ? item.publishAt.substring(0, 16) : item.publishAt;
  }

  @Builder
  swipeDeleteButton(item: AnnouncementInfo) {
    Button('删除')
      .type(ButtonType.Normal)
      .fontSize(14)
      .fontWeight(FontWeight.Medium)
      .fontColor(Color.White)
      .backgroundColor(COLOR_DANGER)
      .borderRadius(0)
      .width(72)
      .height('100%')
      .onClick(() => {
        this.deleteNotification(item);
      })
  }

  build() {
    Column() {
      // ===== 顶栏：返回 + 标题 + 清空入口 =====
      Row() {
        Text('←')
          .fontSize(22)
          .fontColor('#111827')
          .onClick(() => {
            router.back();
          })
        Text('通知中心')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .margin({ left: 12 })
          .layoutWeight(1)
        if (this.notifications.length > 0) {
          Text('清空所有消息')
            .fontSize(13)
            .fontColor(COLOR_DANGER)
            .padding({ left: 8, top: 6, bottom: 6 })
            .onClick(() => {
              this.confirmClearAll();
            })
        }
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 16 })

      if (this.loading) {
        Column({ space: 8 }) {
          LoadingProgress()
            .width(36)
            .height(36)
            .color('#7C3AED')
          Text('正在加载通知…')
            .fontSize(13)
            .fontColor(COLOR_TEXT_SECONDARY)
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        if (this.notifications.length === 0) {
          Column({ space: 8 }) {
            Text('🔔')
              .fontSize(36)
            Text('暂无通知记录')
              .fontSize(14)
              .fontColor(COLOR_TEXT_SECONDARY)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          // ===== 通知列表：顶格排列，右滑显示删除 =====
          List() {
            ForEach(this.notifications, (item: AnnouncementInfo) => {
              ListItem() {
                Column({ space: 6 }) {
                  Row() {
                    Text(item.title)
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor('#111827')
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)
                    Text('›')
                      .fontSize(16)
                      .fontColor(COLOR_TEXT_TERTIARY)
                      .margin({ left: 6 })
                  }
                  .width('100%')
                  Text(item.content)
                    .fontSize(12)
                    .fontColor(COLOR_TEXT_SECONDARY)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width('100%')
                  if (item.publishAt !== '') {
                    Text(this.displayTime(item))
                      .fontSize(11)
                      .fontColor(COLOR_TEXT_TERTIARY)
                      .width('100%')
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .padding({ left: 16, right: 16, top: 14, bottom: 14 })
                .width('100%')
                .onClick(() => {
                  this.goDetail(item);
                })
              }
              .swipeAction({
                start: {
                  builder: (): void => {
                    this.swipeDeleteButton(item)
                  }
                },
                edgeEffect: SwipeEdgeEffect.Spring
              })
            }, (item: AnnouncementInfo) => item.id.toString())
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
          .divider({ strokeWidth: 1, color: '#F3F4F6', startMargin: 16, endMargin: 16 })
        }
      }
    }
    .width('100%')
    .height('100%')
  }
}
