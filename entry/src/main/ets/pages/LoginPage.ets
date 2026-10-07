import { router } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AuthService, AuthResult, SavedUser } from '../services/AuthService';
import {
  COLOR_DANGER,
  COLOR_PRIMARY,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'LoginPage';

const RESULT_TEXT: Record<string, string> = {
  'ok': '操作成功',
  'conflict': '用户名已被注册',
  'badCredentials': '用户名或密码错误',
  'invalidInput': '用户名 2-32 位，密码至少 6 位',
  'networkError': '网络异常，请确认服务器可达后重试'
};

function resultText(result: AuthResult): string {
  const text: string = RESULT_TEXT[result];
  return text === undefined ? '操作失败' : text;
}

@Entry
@Component
struct LoginPage {
  @State username: string = '';
  @State password: string = '';
  @State registerMode: boolean = false;
  @State busy: boolean = false;
  @State message: string = '';
  @State messageOk: boolean = false;
  @State savedUser: SavedUser | undefined = undefined;
  private authSvc: AuthService = new AuthService();

  aboutToAppear(): void {
    this.loadSaved();
  }

  async loadSaved(): Promise<void> {
    try {
      this.savedUser = await this.authSvc.loadSaved(getContext(this));
    } catch (error) {
      hilog.warn(0x0000, TAG, 'loadSaved failed: %{public}s', JSON.stringify(error));
    }
  }

  async submit(): Promise<void> {
    if (this.busy) {
      return;
    }
    const name: string = this.username.trim();
    if (name === '' || this.password === '') {
      this.message = '请输入用户名和密码';
      this.messageOk = false;
      return;
    }
    this.busy = true;
    this.message = '';
    try {
      let result: AuthResult;
      if (this.registerMode) {
        result = await this.authSvc.register(getContext(this), name, this.password);
        if (result === 'ok') {
          result = await this.authSvc.login(getContext(this), name, this.password);
        }
      } else {
        result = await this.authSvc.login(getContext(this), name, this.password);
      }
      if (result === 'ok') {
        this.savedUser = await this.authSvc.loadSaved(getContext(this));
        this.message = '登录成功';
        this.messageOk = true;
      } else {
        this.message = resultText(result);
        this.messageOk = false;
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'submit failed: %{public}s', JSON.stringify(error));
      this.message = '操作失败，请重试';
      this.messageOk = false;
    }
    this.busy = false;
  }

  async doLogout(): Promise<void> {
    await this.authSvc.logout(getContext(this));
    this.savedUser = undefined;
    this.username = '';
    this.password = '';
    this.message = '已退出登录';
    this.messageOk = true;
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
        Text('账号')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .layoutWeight(1)
      }
      .width('100%')

      if (this.savedUser !== undefined) {
        Column({ space: 8 }) {
          Text(`当前登录：${this.savedUser.username}`)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
          Text('JWT 已通过 AES-256-GCM 加密存储于本地')
            .fontSize(12)
            .fontColor(COLOR_TEXT_TERTIARY)
          Button('退出登录')
            .width('100%')
            .height(40)
            .fontSize(14)
            .backgroundColor(COLOR_UNSELECTED)
            .fontColor(COLOR_DANGER)
            .margin({ top: 4 })
            .onClick(() => {
              this.doLogout();
            })
        }
        .width('100%')
        .padding(16)
        .backgroundColor('#F9FAFB')
        .borderRadius(12)
        .alignItems(HorizontalAlign.Start)
      } else {
        Text(this.registerMode ? '注册新账号' : '登录云端账号')
          .fontSize(15)
          .fontColor(COLOR_TEXT_SECONDARY)
          .width('100%')

        TextInput({ placeholder: '用户名（2-32 位）', text: this.username })
          .width('100%')
          .height(44)
          .onChange((value: string) => {
            this.username = value;
          })

        TextInput({ placeholder: '密码（至少 6 位）', text: this.password })
          .width('100%')
          .height(44)
          .type(InputType.Password)
          .onChange((value: string) => {
            this.password = value;
          })

        Row({ space: 12 }) {
          Text(this.registerMode ? '已有账号？去登录' : '没有账号？去注册')
            .fontSize(13)
            .fontColor(COLOR_PRIMARY)
            .onClick(() => {
              this.registerMode = !this.registerMode;
              this.message = '';
            })
          Blank()
          Text('演示账号 demo / huanghe2026')
            .fontSize(12)
            .fontColor(COLOR_TEXT_TERTIARY)
        }
        .width('100%')

        Button(this.busy ? '处理中…' : (this.registerMode ? '注册并登录' : '登录'))
          .width('100%')
          .height(44)
          .fontSize(16)
          .backgroundColor(COLOR_PRIMARY)
          .enabled(!this.busy)
          .onClick(() => {
            this.submit();
          })
      }

      if (this.message !== '') {
        Text(this.message)
          .fontSize(13)
          .fontColor(this.messageOk ? '#38A169' : COLOR_DANGER)
          .width('100%')
      }
    }
    .padding(16)
    .width('100%')
    .height('100%')
    .alignItems(HorizontalAlign.Start)
  }
}
