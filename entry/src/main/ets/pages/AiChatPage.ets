import { router } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { preferences } from '@kit.ArkData';
import { BusinessError } from '@kit.BasicServicesKit';
import { CloudBizService, AiChatMessage, AiChatResult } from '../services/CloudBizService';
import { CloudSyncService } from '../services/CloudSyncService';
import {
  COLOR_PRIMARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'AiChatPage';

const PREF_STORE = 'ai_chat_history';
const PREF_KEY = 'messages';
const PAGE_SIZE = 20;     // 首次/每次下拉加载的条数
const MAX_SAVED = 200;    // 本地最多保留的对话条数

const WELCOME: string = '你好！我是豫河文脉 AI 遗址助手，熟悉 App 收录的 35 处黄河流域遗址。可以问我：\n· 仰韶村遗址为什么重要？\n· 哪些遗址适合亲子研学？\n· 隋唐洛阳城遗址该怎么逛？';

interface ChatBubble {
  role: string;      // 'user' | 'assistant'
  content: string;
  welcome: boolean;  // 欢迎语：不入库、不发送给模型
}

interface ChatBubbleRaw {
  role?: string;
  content?: string;
}

@Entry
@Component
struct AiChatPage {
  @State bubbles: ChatBubble[] = [];
  @State input: string = '';
  @State sending: boolean = false;
  @State refreshing: boolean = false;
  @State olderRemaining: number = 0;
  private allBubbles: ChatBubble[] = [];  // 完整历史（内存）
  private shownCount: number = 0;         // 当前展示的条数（从最新往回数）
  private cloudSvc: CloudBizService = new CloudBizService();
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.loadHistory();
    this.syncFromCloud();
  }

  /** 已登录时拉取云端对话历史（多设备共享）；云端比本地新则覆盖本地缓存。 */
  private async syncFromCloud(): Promise<void> {
    try {
      const cloudMsgs: AiChatMessage[] | undefined =
        await CloudSyncService.pullChatHistory(getContext(this));
      if (cloudMsgs === undefined) {
        return;
      }
      if (cloudMsgs.length > this.allBubbles.length) {
        this.allBubbles = [];
        for (let i = 0; i < cloudMsgs.length; i++) {
          this.allBubbles.push({ role: cloudMsgs[i].role, content: cloudMsgs[i].content, welcome: false });
        }
        this.shownCount = 0;
        this.applyPaging(true);
        this.saveHistory();
      } else if (this.allBubbles.length > 0) {
        // 本地比云端新（如首次登录迁移），把本地上传到云端
        this.uploadCloudChat();
      }
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'syncFromCloud failed: %{public}s', JSON.stringify(err));
    }
  }

  /** 将当前完整对话上传云端（已登录时），本地最多 200 条。 */
  private uploadCloudChat(): void {
    const start: number = Math.max(0, this.allBubbles.length - MAX_SAVED);
    const messages: AiChatMessage[] = [];
    for (let i = start; i < this.allBubbles.length; i++) {
      messages.push({ role: this.allBubbles[i].role, content: this.allBubbles[i].content });
    }
    CloudSyncService.pushChatHistory(getContext(this), messages);
  }

  // ===== 历史对话持久化 =====

  private async loadHistory(): Promise<void> {
    try {
      const pref: preferences.Preferences =
        await preferences.getPreferences(getContext(this), PREF_STORE);
      const value: preferences.ValueType = await pref.get(PREF_KEY, '[]');
      let raw: string = '[]';
      if (typeof value === 'string') {
        raw = value;
      }
      const parsed: ChatBubbleRaw[] = JSON.parse(raw) as ChatBubbleRaw[];
      if (Array.isArray(parsed)) {
        for (let i = 0; i < parsed.length; i++) {
          const item: ChatBubbleRaw = parsed[i];
          if (typeof item.role === 'string' && typeof item.content === 'string'
            && item.content !== '' && (item.role === 'user' || item.role === 'assistant')) {
            this.allBubbles.push({ role: item.role, content: item.content, welcome: false });
          }
        }
      }
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'loadHistory failed: %{public}s', JSON.stringify(err));
    }
    this.applyPaging(true);
  }

  private async saveHistory(): Promise<void> {
    try {
      const pref: preferences.Preferences =
        await preferences.getPreferences(getContext(this), PREF_STORE);
      const start: number = Math.max(0, this.allBubbles.length - MAX_SAVED);
      const raw: ChatBubbleRaw[] = [];
      for (let i = start; i < this.allBubbles.length; i++) {
        raw.push({ role: this.allBubbles[i].role, content: this.allBubbles[i].content });
      }
      await pref.put(PREF_KEY, JSON.stringify(raw));
      await pref.flush();
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'saveHistory failed: %{public}s', JSON.stringify(err));
    }
  }

  /** 根据 allBubbles / shownCount 计算当前展示窗口 */
  private applyPaging(scrollBottom: boolean): void {
    if (this.allBubbles.length === 0) {
      this.bubbles = [{ role: 'assistant', content: WELCOME, welcome: true }];
      this.shownCount = 0;
      this.olderRemaining = 0;
      return;
    }
    if (this.shownCount === 0) {
      this.shownCount = Math.min(PAGE_SIZE, this.allBubbles.length);
    }
    this.bubbles = this.allBubbles.slice(this.allBubbles.length - this.shownCount);
    this.olderRemaining = this.allBubbles.length - this.shownCount;
    if (scrollBottom) {
      this.scrollToEnd();
    }
  }

  /** 下拉刷新：每次多加载 PAGE_SIZE 条更早对话 */
  private onPullRefresh(): void {
    if (this.shownCount >= this.allBubbles.length) {
      this.refreshing = false;
      this.getUIContext().getPromptAction().showToast({ message: '已加载全部历史对话', duration: 1500 });
      return;
    }
    setTimeout(() => {
      this.shownCount = Math.min(this.shownCount + PAGE_SIZE, this.allBubbles.length);
      this.applyPaging(false);
      this.refreshing = false;
    }, 350);
  }

  private scrollToEnd(): void {
    setTimeout(() => {
      this.scroller.scrollEdge(Edge.Bottom);
    }, 100);
  }

  // ===== 发送 =====

  async sendMessage(): Promise<void> {
    const text: string = this.input.trim();
    if (this.sending || text === '') {
      return;
    }
    this.input = '';
    this.allBubbles.push({ role: 'user', content: text, welcome: false });
    this.shownCount = Math.min(this.shownCount + 1, this.allBubbles.length);
    this.applyPaging(true);
    this.sending = true;
    try {
      const history: AiChatMessage[] = [];
      for (let i = 0; i < this.allBubbles.length; i++) {
        const msg: AiChatMessage = {
          role: this.allBubbles[i].role,
          content: this.allBubbles[i].content
        };
        history.push(msg);
      }
      const result: AiChatResult = await this.cloudSvc.aiChat(history);
      if (result.ok) {
        this.allBubbles.push({ role: 'assistant', content: result.reply, welcome: false });
      } else {
        this.allBubbles.push({ role: 'assistant', content: result.reason, welcome: false });
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'sendMessage failed: %{public}s', JSON.stringify(error));
      this.allBubbles.push({ role: 'assistant', content: 'AI 服务异常，请稍后重试', welcome: false });
    }
    this.shownCount = Math.min(this.shownCount + 1, this.allBubbles.length);
    this.applyPaging(true);
    this.sending = false;
    this.saveHistory();
    this.uploadCloudChat();
  }

  build() {
    Column() {
      // ===== 顶栏 =====
      Row({ space: 12 }) {
        Button('返回')
          .fontSize(14)
          .backgroundColor(COLOR_UNSELECTED)
          .fontColor('#111827')
          .onClick(() => {
            router.back();
          })
        Column({ space: 2 }) {
          Text('AI 遗址助手')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#111827')
          Text('由 MiMo 大模型驱动 · 登录后云端同步')
            .fontSize(11)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ top: 14, bottom: 12 })

      // ===== 更早对话提示 =====
      if (this.olderRemaining > 0) {
        Text(`下拉查看更早的对话（还有 ${this.olderRemaining} 条）`)
          .fontSize(11)
          .fontColor(COLOR_TEXT_TERTIARY)
          .alignSelf(ItemAlign.Center)
          .padding({ bottom: 6 })
      }

      // ===== 消息列表（下拉加载历史） =====
      Refresh({ refreshing: $$this.refreshing }) {
        Scroll(this.scroller) {
          Column({ space: 12 }) {
            ForEach(this.bubbles, (bubble: ChatBubble, index: number) => {
              this.bubbleView(bubble)
            }, (bubble: ChatBubble, index: number) => bubble.role + '_' + index.toString())
            if (this.sending) {
              Row() {
                Text('AI 正在思考…')
                  .fontSize(13)
                  .fontColor(COLOR_TEXT_TERTIARY)
                  .backgroundColor(COLOR_UNSELECTED)
                  .borderRadius(14)
                  .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                Blank()
              }
              .width('100%')
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
      .layoutWeight(1)
      .width('100%')
      .onRefreshing(() => {
        this.onPullRefresh();
      })

      // ===== 输入区 =====
      Row({ space: 10 }) {
        TextInput({ placeholder: '问点什么，如：二里头遗址的发现意义？', text: this.input })
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .backgroundColor(COLOR_UNSELECTED)
          .borderRadius(999)
          .enabled(!this.sending)
          .onChange((value: string) => {
            this.input = value;
          })
          .onSubmit(() => {
            this.sendMessage();
          })
        Button(this.sending ? '…' : '发送')
          .fontSize(14)
          .height(40)
          .padding({ left: 18, right: 18 })
          .borderRadius(999)
          .backgroundColor(COLOR_PRIMARY)
          .enabled(!this.sending && this.input.trim() !== '')
          .onClick(() => {
            this.sendMessage();
          })
      }
      .width('100%')
      .padding({ top: 10, bottom: 6 })
      .alignItems(VerticalAlign.Center)
    }
    .padding({ left: 16, right: 16 })
    .width('100%')
    .height('100%')
  }

  @Builder
  bubbleView(bubble: ChatBubble) {
    if (bubble.role === 'user') {
      Row() {
        Blank()
        Column() {
          Text(bubble.content)
            .fontSize(14)
            .fontColor('#FFFFFF')
            .lineHeight(22)
        }
        .backgroundColor(COLOR_PRIMARY)
        .borderRadius(14)
        .padding(12)
        .constraintSize({ maxWidth: '80%' })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
    } else {
      Row() {
        Column() {
          Text(bubble.content)
            .fontSize(14)
            .fontColor('#111827')
            .lineHeight(22)
        }
        .backgroundColor(COLOR_UNSELECTED)
        .borderRadius(14)
        .padding(12)
        .constraintSize({ maxWidth: '80%' })
        .alignItems(HorizontalAlign.Start)
        Blank()
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
    }
  }
}
