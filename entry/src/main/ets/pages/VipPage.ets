import { router } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AuthService, SavedUser } from '../services/AuthService';
import {
  CloudBizService,
  MembershipInfo,
  PurchaseResult,
  VipPlanInfo
} from '../services/CloudBizService';
import {
  COLOR_DANGER,
  COLOR_PRIMARY,
  COLOR_SELECTED,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'VipPage';

function parseBenefits(plan: VipPlanInfo): string[] {
  try {
    const parsed: string[] = JSON.parse(plan.benefits) as string[];
    const list: string[] = [];
    for (let i = 0; i < parsed.length; i++) {
      if (typeof parsed[i] === 'string') {
        list.push(parsed[i]);
      }
    }
    return list;
  } catch (error) {
    hilog.warn(0x0000, TAG, 'benefits parse failed for plan %{public}d', plan.id);
  }
  return [];
}

function shortDate(iso: string): string {
  return iso.length >= 10 ? iso.substring(0, 10) : iso;
}

// 离线兜底套餐：与服务器 /vip/plans 数据保持一致，无网时会员中心展示不变
function builtinPlans(): VipPlanInfo[] {
  const list: VipPlanInfo[] = [];
  list.push({
    id: 1,
    name: '体验会员',
    price: 6,
    durationDays: 30,
    benefits: '["高清遗址图集", "AI 智能推荐（每日 20 次）"]'
  });
  list.push({
    id: 2,
    name: '年费会员',
    price: 68,
    durationDays: 365,
    benefits: '["高清遗址图集", "AI 智能推荐（不限次）", "3D 漫游高清纹理", "专属知识图谱主题"]'
  });
  list.push({
    id: 3,
    name: '终身会员',
    price: 198,
    durationDays: 36500,
    benefits: '["年费会员全部权益", "后续新增场景免费", "优先参与新功能内测"]'
  });
  return list;
}

@Entry
@Component
struct VipPage {
  @State plans: VipPlanInfo[] = [];
  @State membership: MembershipInfo | undefined = undefined;
  @State savedUser: SavedUser | undefined = undefined;
  @State busy: boolean = false;
  @State message: string = '';
  @State messageOk: boolean = false;
  @State planLoaded: boolean = false;
  private authSvc: AuthService = new AuthService();
  private cloudSvc: CloudBizService = new CloudBizService();

  aboutToAppear(): void {
    this.loadAll();
  }

  async loadAll(): Promise<void> {
    try {
      this.savedUser = await this.authSvc.loadSaved(getContext(this));
      if (this.savedUser !== undefined) {
        this.membership = await this.cloudSvc.fetchMembership(this.savedUser.token);
      }
      this.plans = await this.cloudSvc.fetchVipPlans();
      if (this.plans.length === 0) {
        this.plans = builtinPlans();
      }
      this.planLoaded = true;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'loadAll failed: %{public}s', JSON.stringify(error));
    }
  }

  async purchase(planId: number): Promise<void> {
    if (this.busy) {
      return;
    }
    if (this.savedUser === undefined) {
      this.message = '请先在「我的」页登录后再购买';
      this.messageOk = false;
      return;
    }
    this.busy = true;
    this.message = '';
    try {
      const result: PurchaseResult = await this.cloudSvc.purchasePlan(this.savedUser.token, planId);
      if (result.outcome === 'ok' && result.membership !== null) {
        this.membership = result.membership;
        this.message = '开通成功，感谢支持！';
        this.messageOk = true;
      } else if (result.outcome === 'needLogin') {
        this.message = '登录已过期，请重新登录';
        this.messageOk = false;
      } else {
        this.message = '网络异常，购买失败，请稍后重试';
        this.messageOk = false;
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'purchase failed: %{public}s', JSON.stringify(error));
      this.message = '购买失败，请重试';
      this.messageOk = false;
    }
    this.busy = false;
  }

  @Builder
  membershipCard() {
    Column({ space: 6 }) {
      if (this.membership !== undefined && this.membership.active) {
        Text(`${this.membership.planName} · 生效中`)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
        Text(`有效期至 ${shortDate(this.membership.expireAt)}`)
          .fontSize(13)
          .fontColor(COLOR_TEXT_SECONDARY)
      } else if (this.membership !== undefined) {
        Text(`${this.membership.planName} · 已过期`)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
        Text(`过期于 ${shortDate(this.membership.expireAt)}，可续费恢复权益`)
          .fontSize(13)
          .fontColor(COLOR_TEXT_SECONDARY)
      } else {
        Text(this.savedUser !== undefined ? '尚未开通会员' : '尚未开通会员（未登录）')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
        Text('开通会员解锁高清图集、AI 推荐与 3D 高清纹理')
          .fontSize(13)
          .fontColor(COLOR_TEXT_SECONDARY)
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(COLOR_SELECTED)
    .borderRadius(12)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  planCard(plan: VipPlanInfo) {
    Column({ space: 8 }) {
      Row() {
        Text(plan.name)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')
        Blank()
        Text(`¥${plan.price}`)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_PRIMARY)
      }
      .width('100%')

      Text(plan.durationDays >= 36500 ? '永久有效' : `${plan.durationDays} 天`)
        .fontSize(12)
        .fontColor(COLOR_TEXT_TERTIARY)

      Column({ space: 4 }) {
        ForEach(parseBenefits(plan), (benefit: string) => {
          Text(`· ${benefit}`)
            .fontSize(13)
            .fontColor(COLOR_TEXT_SECONDARY)
        }, (benefit: string) => benefit)
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')

      Button(this.busy ? '处理中…' : '立即开通')
        .width('100%')
        .height(38)
        .fontSize(14)
        .backgroundColor(COLOR_PRIMARY)
        .enabled(!this.busy)
        .margin({ top: 4 })
        .onClick(() => {
          this.purchase(plan.id);
        })
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#F9FAFB')
    .borderRadius(12)
    .alignItems(HorizontalAlign.Start)
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Row({ space: 12 }) {
          Button('返回')
            .fontSize(14)
            .backgroundColor(COLOR_UNSELECTED)
            .fontColor('#111827')
            .onClick(() => {
              router.back();
            })
          Text('会员中心')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#111827')
            .layoutWeight(1)
        }
        .width('100%')

        this.membershipCard()

        if (this.message !== '') {
          Text(this.message)
            .fontSize(13)
            .fontColor(this.messageOk ? '#38A169' : COLOR_DANGER)
            .width('100%')
        }

        if (this.plans.length > 0) {
          ForEach(this.plans, (plan: VipPlanInfo) => {
            this.planCard(plan)
          }, (plan: VipPlanInfo) => plan.id.toString())
        } else if (this.planLoaded) {
          Text('服务器暂不可达，会员套餐加载失败（离线不影响本地功能）')
            .fontSize(13)
            .fontColor(COLOR_TEXT_TERTIARY)
            .width('100%')
        }
      }
      .padding(16)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }
}
