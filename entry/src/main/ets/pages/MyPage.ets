import { router } from '@kit.ArkUI';
import { BusinessError, emitter } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AuthService, SavedUser, UserProfile } from '../services/AuthService';
import { CloudBizService, MembershipInfo } from '../services/CloudBizService';
import { DbHelper } from '../repository/DbHelper';
import { GuideRepository } from '../repository/GuideRepository';
import { Guide, EVENT_GUIDES_CHANGED } from '../model/Guide';
import {
  COLOR_PRIMARY,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY
} from '../common/constants/Constants';

const TAG = 'MyPage';

function goTo(route: string): void {
  router.pushUrl({ url: route })
    .catch((error: BusinessError) => {
      hilog.error(0x0000, TAG, 'pushUrl %{public}s failed: %{public}s', route, JSON.stringify(error));
    });
}

@Component
export struct MyPage {
  @State savedUser: SavedUser | undefined = undefined;
  @State profile: UserProfile | undefined = undefined;
  @State membership: MembershipInfo | undefined = undefined;
  @State myGuides: Guide[] = [];
  @Consume @Watch('onRefreshTick') refreshTick: number;
  private authSvc: AuthService = new AuthService();
  private cloudSvc: CloudBizService = new CloudBizService();

  private onGuidesChanged = (data: emitter.EventData): void => {
    this.loadMyGuides();
  };

  aboutToAppear(): void {
    this.reload();
    const event: emitter.InnerEvent = { eventId: EVENT_GUIDES_CHANGED };
    emitter.on(event, this.onGuidesChanged);
  }

  aboutToDisappear(): void {
    emitter.off(EVENT_GUIDES_CHANGED, this.onGuidesChanged);
  }

  private onRefreshTick(): void {
    this.reload();
  }

  private async reload(): Promise<void> {
    try {
      this.savedUser = await this.authSvc.loadSaved(getContext(this));
      if (this.savedUser !== undefined) {
        this.profile = await this.authSvc.fetchProfile(getContext(this));
        this.membership = await this.cloudSvc.fetchMembership(this.savedUser.token);
      } else {
        this.profile = undefined;
        this.membership = undefined;
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'reload failed: %{public}s', JSON.stringify(error));
    }
    await this.loadMyGuides();
  }

  /** "我的攻略"按作者过滤：登录用用户名，未登录归入"游客" */
  private myAuthor(): string {
    return this.savedUser !== undefined ? this.savedUser.username : '游客';
  }

  private async loadMyGuides(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: GuideRepository = new GuideRepository(store);
      this.myGuides = await repo.listGuidesByAuthor(this.myAuthor());
    } catch (error) {
      hilog.warn(0x0000, TAG, 'loadMyGuides failed: %{public}s', JSON.stringify(error));
    }
  }

  private displayName(): string {
    if (this.profile !== undefined && this.profile.nickname !== '') {
      return this.profile.nickname;
    }
    if (this.savedUser !== undefined) {
      return this.savedUser.username;
    }
    return '未登录';
  }

  private avatarSource(): string {
    if (this.profile !== undefined && this.profile.avatarUrl !== '') {
      return this.profile.avatarUrl;
    }
    return '';
  }

  private avatarInitial(): string {
    const name: string = this.displayName();
    return name.length > 0 ? name.substring(0, 1) : '客';
  }

  private memberText(): string {
    if (this.membership !== undefined && this.membership.active) {
      const expire: string = this.membership.expireAt.length >= 10
        ? this.membership.expireAt.substring(0, 10) : this.membership.expireAt;
      return `${this.membership.planName} · 有效期至 ${expire}`;
    }
    if (this.savedUser !== undefined) {
      return '尚未开通会员';
    }
    return '登录后可同步收藏与攻略';
  }

  private confirmLogout(): void {
    AlertDialog.show({
      title: '退出登录',
      message: '确定退出当前账号吗？本地数据仍会保留。',
      primaryButton: {
        value: '取消',
        action: (): void => {
        }
      },
      secondaryButton: {
        value: '退出',
        action: (): void => {
          this.logout();
        }
      },
      cancel: (): void => {
      }
    });
  }

  private async logout(): Promise<void> {
    try {
      await this.authSvc.logout(getContext(this));
      this.getUIContext().getPromptAction().showToast({ message: '已退出登录', duration: 2000 });
    } catch (error) {
      hilog.warn(0x0000, TAG, 'logout failed: %{public}s', JSON.stringify(error));
    }
    await this.reload();
  }

  @Builder
  entryRow(icon: Resource, label: string, route: string) {
    Row({ space: 12 }) {
      Image(icon)
        .width(22)
        .height(22)
        .objectFit(ImageFit.Contain)
      Text(label)
        .fontSize(15)
        .fontColor('#111827')
        .layoutWeight(1)
      Text('›')
        .fontSize(18)
        .fontColor(COLOR_TEXT_TERTIARY)
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
    .onClick(() => {
      goTo(route);
    })
  }

  @Builder
  accountAvatar() {
    if (this.avatarSource().startsWith('http')) {
      Image(this.avatarSource())
        .width(56)
        .height(56)
        .borderRadius(28)
        .objectFit(ImageFit.Cover)
        .alt($r('app.media.startIcon'))
        .onClick(() => {
          goTo('pages/LoginPage');
        })
    } else if (this.avatarSource() !== '') {
      Text(this.avatarSource())
        .fontSize(26)
        .width(56)
        .height(56)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          goTo('pages/LoginPage');
        })
    } else {
      Text(this.avatarInitial())
        .fontSize(22)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .width(56)
        .height(56)
        .borderRadius(28)
        .backgroundColor('#1A1A1A')
        .onClick(() => {
          goTo('pages/LoginPage');
        })
    }
  }

  /** 我的攻略入口行：显示数量，点击进入我的攻略独立页 */
  @Builder
  guideEntryRow() {
    Row({ space: 12 }) {
      Image($r('app.media.icon_myguide'))
        .width(22)
        .height(22)
        .objectFit(ImageFit.Contain)
      Text('我的攻略')
        .fontSize(15)
        .fontColor('#111827')
        .layoutWeight(1)
      Text(this.myGuides.length > 0 ? `${this.myGuides.length} 篇` : '去记录')
        .fontSize(12)
        .fontColor(COLOR_TEXT_TERTIARY)
      Text('›')
        .fontSize(18)
        .fontColor(COLOR_TEXT_TERTIARY)
    }
    .width('100%')
    .padding({ top: 13, bottom: 13 })
    .onClick(() => {
      goTo('pages/MyGuidesPage');
    })
  }

  build() {
    Column() {
      Text('我的')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#111827')
        .width('100%')
        .padding({ left: 16, right: 16, top: 2, bottom: 0 })

      Scroll() {
        Column({ space: 16 }) {
          // ===== 账号卡片 =====
          Row({ space: 14 }) {
            this.accountAvatar()
            Column({ space: 5 }) {
              Text(this.displayName())
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor('#111827')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.memberText())
                .fontSize(12)
                .fontColor(COLOR_TEXT_SECONDARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            if (this.savedUser !== undefined) {
              Text('退出')
                .fontSize(13)
                .fontColor(COLOR_TEXT_TERTIARY)
                .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                .borderRadius(999)
                .border({ width: 1, color: '#E5E7EB' })
                .onClick(() => {
                  this.confirmLogout();
                })
            } else {
              Text('登录 / 注册')
                .fontSize(13)
                .fontColor('#FFFFFF')
                .backgroundColor(COLOR_PRIMARY)
                .borderRadius(999)
                .padding({ left: 14, right: 14, top: 6, bottom: 6 })
                .onClick(() => {
                  goTo('pages/LoginPage');
                })
            }
          }
          .width('100%')
          .padding(16)
          .backgroundColor('#F9FAFB')
          .borderRadius(14)
          .alignItems(VerticalAlign.Center)

          // ===== 快捷入口 =====
          Column() {
            this.guideEntryRow()
            Divider().color('#F3F4F6').strokeWidth(1)
            this.entryRow($r('app.media.icon_member'), '会员中心', 'pages/VipPage')
            Divider().color('#F3F4F6').strokeWidth(1)
            this.entryRow($r('app.media.icon_notification'), '通知中心', 'pages/NotificationCenterPage')
            Divider().color('#F3F4F6').strokeWidth(1)
            this.entryRow($r('app.media.icon_backup'), '数据备份', 'pages/BackupPage')
            Divider().color('#F3F4F6').strokeWidth(1)
            this.entryRow($r('app.media.icon_datasource'), '数据来源', 'pages/DataSourcesPage')
            Divider().color('#F3F4F6').strokeWidth(1)
            this.entryRow($r('app.media.icon_roam3d'), '3D 漫游', 'pages/RoamPage')
            Divider().color('#F3F4F6').strokeWidth(1)
            this.entryRow($r('app.media.icon_aiqa'), 'AI 问答', 'pages/AiChatPage')
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 4, bottom: 4 })
          .backgroundColor('#F9FAFB')
          .borderRadius(14)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 0, bottom: 30 })
      }
      .align(Alignment.Top)
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}
