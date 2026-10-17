import { router } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { AuthService, AuthResult, SavedUser, UserProfile, EmailSendResult } from '../services/AuthService';
import { CloudSyncService } from '../services/CloudSyncService';
import { OssAssetService } from '../services/OssAssetService';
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

const AVATAR_CHOICES: string[] = ['🐉', '🌊', '🏺', '🦊', '🙂', '🧑', '👩', '👨', '👵', '👴', '🧒'];
const GENDER_CHOICES: string[] = ['男', '女', '保密'];
const EMAIL_RE: RegExp = /^.+@.+\..+$/;
const AVATAR_MAX_BYTES: number = 10 * 1024 * 1024;

function resultText(result: AuthResult): string {
  const text: string = RESULT_TEXT[result];
  return text === undefined ? '操作失败' : text;
}

function pad2(n: number): string {
  return n < 10 ? `0${n}` : `${n}`;
}

@Entry
@Component
struct LoginPage {
  @State username: string = '';
  @State password: string = '';
  @State codeLoginMode: boolean = false;
  @State busy: boolean = false;
  @State message: string = '';
  @State messageOk: boolean = false;
  @State savedUser: SavedUser | undefined = undefined;
  @State profileLoaded: boolean = false;
  @State accountName: string = '';
  @State nickname: string = '';
  @State avatarUrl: string = '';
  @State gender: string = '保密';
  @State birthday: string = '';
  @State email: string = '';
  @State savingProfile: boolean = false;
  @State avatarBusy: boolean = false;
  @State bindOpen: boolean = false;
  @State bindEmailInput: string = '';
  @State bindCode: string = '';
  @State bindCountdown: number = 0;
  @State bindBusy: boolean = false;
  @State codeLoginEmail: string = '';
  @State codeLoginCode: string = '';
  @State loginCountdown: number = 0;
  @State codeLoginBusy: boolean = false;
  // 修改密码（账号页）
  @State pwdOpen: boolean = false;
  @State pwdVerified: boolean = false;
  @State oldPassword: string = '';
  @State newPassword: string = '';
  @State newPassword2: string = '';
  @State pwdBusy: boolean = false;
  @State pwdResetOpen: boolean = false;
  @State pwdResetEmail: string = '';
  @State pwdResetCode: string = '';
  @State pwdResetNew: string = '';
  @State resetCountdown: number = 0;
  @State pwdResetBusy: boolean = false;
  // 登录页：邮箱注册 / 忘记密码
  @State regOpen: boolean = false;
  @State regEmail: string = '';
  @State regCode: string = '';
  @State regPassword: string = '';
  @State regPassword2: string = '';
  @State regCountdown: number = 0;
  @State regBusy: boolean = false;
  @State fgOpen: boolean = false;
  @State fgEmail: string = '';
  @State fgCode: string = '';
  @State fgNewPassword: string = '';
  @State fgCountdown: number = 0;
  @State fgBusy: boolean = false;
  private authSvc: AuthService = new AuthService();
  private ossSvc: OssAssetService = new OssAssetService();
  private bindTimer: number = -1;
  private loginTimer: number = -1;
  private resetTimer: number = -1;
  private regTimer: number = -1;
  private fgTimer: number = -1;

  aboutToAppear(): void {
    this.loadSaved();
  }

  aboutToDisappear(): void {
    if (this.bindTimer >= 0) {
      clearInterval(this.bindTimer);
    }
    if (this.loginTimer >= 0) {
      clearInterval(this.loginTimer);
    }
    if (this.resetTimer >= 0) {
      clearInterval(this.resetTimer);
    }
    if (this.regTimer >= 0) {
      clearInterval(this.regTimer);
    }
    if (this.fgTimer >= 0) {
      clearInterval(this.fgTimer);
    }
  }

  async loadSaved(): Promise<void> {
    try {
      this.savedUser = await this.authSvc.loadSaved(getContext(this));
      if (this.savedUser !== undefined) {
        this.accountName = this.savedUser.username;
        this.loadProfile();
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'loadSaved failed: %{public}s', JSON.stringify(error));
    }
  }

  async loadProfile(): Promise<void> {
    try {
      const profile: UserProfile | undefined = await this.authSvc.fetchProfile(getContext(this));
      if (profile !== undefined) {
        this.accountName = profile.username;
        this.nickname = profile.nickname;
        this.avatarUrl = profile.avatarUrl;
        this.gender = profile.gender === '' ? '保密' : profile.gender;
        this.birthday = profile.birthday;
        this.email = profile.email;
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'loadProfile failed: %{public}s', JSON.stringify(error));
    }
    this.profileLoaded = true;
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
      const result: AuthResult = await this.authSvc.login(getContext(this), name, this.password);
      if (result === 'ok') {
        this.savedUser = await this.authSvc.loadSaved(getContext(this));
        this.message = '登录成功';
        this.messageOk = true;
        this.profileLoaded = false;
        this.loadProfile();
        // 登录成功后立即全量同步云端用户数据（收藏/图谱/通知状态）
        CloudSyncService.syncAll(getContext(this), true).catch((): void => {
        });
        CloudSyncService.ensureNetworkWatch(getContext(this));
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

  async submitCodeLogin(): Promise<void> {
    if (this.codeLoginBusy) {
      return;
    }
    const email: string = this.codeLoginEmail.trim();
    if (!EMAIL_RE.test(email)) {
      this.message = '请输入正确的邮箱地址';
      this.messageOk = false;
      return;
    }
    if (this.codeLoginCode.trim() === '') {
      this.message = '请输入验证码';
      this.messageOk = false;
      return;
    }
    this.codeLoginBusy = true;
    this.message = '';
    const err: string =
      await this.authSvc.emailLogin(getContext(this), email, this.codeLoginCode.trim());
    if (err === '') {
      this.savedUser = await this.authSvc.loadSaved(getContext(this));
      this.codeLoginEmail = '';
      this.codeLoginCode = '';
      this.message = '登录成功';
      this.messageOk = true;
      this.profileLoaded = false;
      this.loadProfile();
      CloudSyncService.syncAll(getContext(this), true).catch((): void => {
      });
      CloudSyncService.ensureNetworkWatch(getContext(this));
    } else {
      this.message = err;
      this.messageOk = false;
    }
    this.codeLoginBusy = false;
  }

  async sendCodeForLogin(): Promise<void> {
    const email: string = this.codeLoginEmail.trim();
    if (!EMAIL_RE.test(email)) {
      this.message = '请输入正确的邮箱地址';
      this.messageOk = false;
      return;
    }
    if (this.loginCountdown > 0) {
      return;
    }
    const result: EmailSendResult = await this.authSvc.sendEmailCode(email);
    if (result.ok) {
      this.message = result.devCode !== '' ?
        `验证码已发送（开发模式验证码：${result.devCode}）` : '验证码已发送';
      this.messageOk = true;
      this.startLoginCountdown();
    } else {
      this.message = result.reason;
      this.messageOk = false;
    }
  }

  async sendCodeForBind(): Promise<void> {
    const email: string = this.bindEmailInput.trim();
    if (!EMAIL_RE.test(email)) {
      this.message = '请输入正确的邮箱地址';
      this.messageOk = false;
      return;
    }
    if (this.bindCountdown > 0) {
      return;
    }
    const result: EmailSendResult = await this.authSvc.sendEmailCode(email);
    if (result.ok) {
      this.message = result.devCode !== '' ?
        `验证码已发送（开发模式验证码：${result.devCode}）` : '验证码已发送';
      this.messageOk = true;
      this.startBindCountdown();
    } else {
      this.message = result.reason;
      this.messageOk = false;
    }
  }

  async confirmBindEmail(): Promise<void> {
    if (this.bindBusy) {
      return;
    }
    const email: string = this.bindEmailInput.trim();
    if (!EMAIL_RE.test(email)) {
      this.message = '请输入正确的邮箱地址';
      this.messageOk = false;
      return;
    }
    if (this.bindCode.trim() === '') {
      this.message = '请输入验证码';
      this.messageOk = false;
      return;
    }
    this.bindBusy = true;
    const err: string =
      await this.authSvc.bindEmail(getContext(this), email, this.bindCode.trim());
    if (err === '') {
      this.email = email;
      this.bindOpen = false;
      this.bindEmailInput = '';
      this.bindCode = '';
      this.message = '邮箱绑定成功，可使用邮箱验证码登录';
      this.messageOk = true;
      this.loadProfile();
    } else {
      this.message = err;
      this.messageOk = false;
    }
    this.bindBusy = false;
  }

  private startBindCountdown(): void {
    this.bindCountdown = 60;
    this.bindTimer = setInterval(() => {
      this.bindCountdown -= 1;
      if (this.bindCountdown <= 0) {
        this.bindCountdown = 0;
        if (this.bindTimer >= 0) {
          clearInterval(this.bindTimer);
          this.bindTimer = -1;
        }
      }
    }, 1000);
  }

  private startLoginCountdown(): void {
    this.loginCountdown = 60;
    this.loginTimer = setInterval(() => {
      this.loginCountdown -= 1;
      if (this.loginCountdown <= 0) {
        this.loginCountdown = 0;
        if (this.loginTimer >= 0) {
          clearInterval(this.loginTimer);
          this.loginTimer = -1;
        }
      }
    }, 1000);
  }

  private startResetCountdown(): void {
    this.resetCountdown = 60;
    this.resetTimer = setInterval(() => {
      this.resetCountdown -= 1;
      if (this.resetCountdown <= 0) {
        this.resetCountdown = 0;
        if (this.resetTimer >= 0) {
          clearInterval(this.resetTimer);
          this.resetTimer = -1;
        }
      }
    }, 1000);
  }

  private startRegCountdown(): void {
    this.regCountdown = 60;
    this.regTimer = setInterval(() => {
      this.regCountdown -= 1;
      if (this.regCountdown <= 0) {
        this.regCountdown = 0;
        if (this.regTimer >= 0) {
          clearInterval(this.regTimer);
          this.regTimer = -1;
        }
      }
    }, 1000);
  }

  private startFgCountdown(): void {
    this.fgCountdown = 60;
    this.fgTimer = setInterval(() => {
      this.fgCountdown -= 1;
      if (this.fgCountdown <= 0) {
        this.fgCountdown = 0;
        if (this.fgTimer >= 0) {
          clearInterval(this.fgTimer);
          this.fgTimer = -1;
        }
      }
    }, 1000);
  }

  async verifyOldPwd(): Promise<void> {
    if (this.pwdBusy) {
      return;
    }
    if (this.oldPassword === '') {
      this.message = '请输入原密码';
      this.messageOk = false;
      return;
    }
    this.pwdBusy = true;
    this.message = '';
    const err: string =
      await this.authSvc.verifyOldPassword(getContext(this), this.oldPassword);
    if (err === '') {
      this.pwdVerified = true;
      this.message = '原密码验证通过，请输入新密码';
      this.messageOk = true;
    } else {
      this.message = err;
      this.messageOk = false;
    }
    this.pwdBusy = false;
  }

  async confirmChangePwd(): Promise<void> {
    if (this.pwdBusy) {
      return;
    }
    if (this.newPassword.length < 6) {
      this.message = '新密码至少 6 位';
      this.messageOk = false;
      return;
    }
    if (this.newPassword !== this.newPassword2) {
      this.message = '两次输入的新密码不一致';
      this.messageOk = false;
      return;
    }
    this.pwdBusy = true;
    this.message = '';
    const err: string =
      await this.authSvc.changePassword(getContext(this), this.oldPassword, this.newPassword);
    if (err === '') {
      this.pwdOpen = false;
      this.pwdVerified = false;
      this.oldPassword = '';
      this.newPassword = '';
      this.newPassword2 = '';
      this.message = '密码修改成功';
      this.messageOk = true;
    } else {
      this.message = err;
      this.messageOk = false;
    }
    this.pwdBusy = false;
  }

  async sendCodeForPwdReset(): Promise<void> {
    const email: string = this.pwdResetEmail.trim();
    if (!EMAIL_RE.test(email)) {
      this.message = '请输入正确的邮箱地址';
      this.messageOk = false;
      return;
    }
    if (this.resetCountdown > 0) {
      return;
    }
    const result: EmailSendResult = await this.authSvc.sendEmailCode(email);
    if (result.ok) {
      this.message = result.devCode !== '' ?
        `验证码已发送（开发模式验证码：${result.devCode}）` : '验证码已发送';
      this.messageOk = true;
      this.startResetCountdown();
    } else {
      this.message = result.reason;
      this.messageOk = false;
    }
  }

  async confirmPwdReset(): Promise<void> {
    if (this.pwdResetBusy) {
      return;
    }
    const email: string = this.pwdResetEmail.trim();
    if (!EMAIL_RE.test(email)) {
      this.message = '请输入正确的邮箱地址';
      this.messageOk = false;
      return;
    }
    if (this.pwdResetCode.trim() === '') {
      this.message = '请输入验证码';
      this.messageOk = false;
      return;
    }
    if (this.pwdResetNew.length < 6) {
      this.message = '新密码至少 6 位';
      this.messageOk = false;
      return;
    }
    this.pwdResetBusy = true;
    this.message = '';
    const err: string =
      await this.authSvc.resetPassword(email, this.pwdResetCode.trim(), this.pwdResetNew);
    if (err === '') {
      this.pwdResetOpen = false;
      this.pwdOpen = false;
      this.pwdVerified = false;
      this.oldPassword = '';
      this.newPassword = '';
      this.newPassword2 = '';
      this.pwdResetCode = '';
      this.pwdResetNew = '';
      this.message = '密码重置成功，请使用新密码登录';
      this.messageOk = true;
    } else {
      this.message = err;
      this.messageOk = false;
    }
    this.pwdResetBusy = false;
  }

  async sendCodeForReg(): Promise<void> {
    const email: string = this.regEmail.trim();
    if (!EMAIL_RE.test(email)) {
      this.message = '请输入正确的邮箱地址';
      this.messageOk = false;
      return;
    }
    if (this.regCountdown > 0) {
      return;
    }
    const result: EmailSendResult = await this.authSvc.sendEmailCode(email);
    if (result.ok) {
      this.message = result.devCode !== '' ?
        `验证码已发送（开发模式验证码：${result.devCode}）` : '验证码已发送';
      this.messageOk = true;
      this.startRegCountdown();
    } else {
      this.message = result.reason;
      this.messageOk = false;
    }
  }

  async confirmRegister(): Promise<void> {
    if (this.regBusy) {
      return;
    }
    const email: string = this.regEmail.trim();
    if (!EMAIL_RE.test(email)) {
      this.message = '请输入正确的邮箱地址';
      this.messageOk = false;
      return;
    }
    if (this.regCode.trim() === '') {
      this.message = '请输入验证码';
      this.messageOk = false;
      return;
    }
    if (this.regPassword.length < 6) {
      this.message = '密码至少 6 位';
      this.messageOk = false;
      return;
    }
    if (this.regPassword !== this.regPassword2) {
      this.message = '两次输入的密码不一致';
      this.messageOk = false;
      return;
    }
    this.regBusy = true;
    this.message = '';
    const err: string =
      await this.authSvc.registerByEmail(email, this.regCode.trim(), this.regPassword);
    if (err === '') {
      const loginResult: AuthResult =
        await this.authSvc.login(getContext(this), email, this.regPassword);
      if (loginResult === 'ok') {
        this.savedUser = await this.authSvc.loadSaved(getContext(this));
        this.regOpen = false;
        this.regEmail = '';
        this.regCode = '';
        this.regPassword = '';
        this.regPassword2 = '';
        this.message = '注册成功，已自动登录';
        this.messageOk = true;
        this.profileLoaded = false;
        this.loadProfile();
      } else {
        this.message = `注册成功，自动登录失败：${resultText(loginResult)}`;
        this.messageOk = false;
      }
    } else {
      this.message = err;
      this.messageOk = false;
    }
    this.regBusy = false;
  }

  async sendCodeForFg(): Promise<void> {
    const email: string = this.fgEmail.trim();
    if (!EMAIL_RE.test(email)) {
      this.message = '请输入正确的邮箱地址';
      this.messageOk = false;
      return;
    }
    if (this.fgCountdown > 0) {
      return;
    }
    const result: EmailSendResult = await this.authSvc.sendEmailCode(email);
    if (result.ok) {
      this.message = result.devCode !== '' ?
        `验证码已发送（开发模式验证码：${result.devCode}）` : '验证码已发送';
      this.messageOk = true;
      this.startFgCountdown();
    } else {
      this.message = result.reason;
      this.messageOk = false;
    }
  }

  async confirmFgReset(): Promise<void> {
    if (this.fgBusy) {
      return;
    }
    const email: string = this.fgEmail.trim();
    if (!EMAIL_RE.test(email)) {
      this.message = '请输入正确的邮箱地址';
      this.messageOk = false;
      return;
    }
    if (this.fgCode.trim() === '') {
      this.message = '请输入验证码';
      this.messageOk = false;
      return;
    }
    if (this.fgNewPassword.length < 6) {
      this.message = '新密码至少 6 位';
      this.messageOk = false;
      return;
    }
    this.fgBusy = true;
    this.message = '';
    const err: string =
      await this.authSvc.resetPassword(email, this.fgCode.trim(), this.fgNewPassword);
    if (err === '') {
      this.fgOpen = false;
      this.fgEmail = '';
      this.fgCode = '';
      this.fgNewPassword = '';
      this.message = '密码重置成功，请使用新密码登录';
      this.messageOk = true;
    } else {
      this.message = err;
      this.messageOk = false;
    }
    this.fgBusy = false;
  }

  async saveProfile(): Promise<void> {
    if (this.savingProfile || this.savedUser === undefined) {
      return;
    }
    const newName: string = this.accountName.trim();
    if (newName.length < 2 || newName.length > 32) {
      this.message = '用户账号需 2-32 位';
      this.messageOk = false;
      return;
    }
    this.savingProfile = true;
    this.message = '';
    let currentName: string = this.savedUser.username;
    if (newName !== currentName) {
      const err: string = await this.authSvc.updateUsername(getContext(this), newName);
      if (err !== '') {
        this.message = err;
        this.messageOk = false;
        this.savingProfile = false;
        return;
      }
      const refreshed: SavedUser | undefined = await this.authSvc.loadSaved(getContext(this));
      if (refreshed !== undefined) {
        this.savedUser = refreshed;
        currentName = refreshed.username;
      }
    }
    const profile: UserProfile = {
      username: currentName,
      nickname: this.nickname.trim(),
      avatarUrl: this.avatarUrl,
      gender: this.gender,
      birthday: this.birthday,
      email: this.email
    };
    const ok: boolean = await this.authSvc.updateProfile(getContext(this), profile);
    this.message = ok ? '资料已保存' : '保存失败，请检查网络后重试';
    this.messageOk = ok;
    this.savingProfile = false;
  }

  async pickAvatarFromGallery(): Promise<void> {
    if (this.avatarBusy || this.savedUser === undefined) {
      return;
    }
    try {
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const result: photoAccessHelper.PhotoSelectResult = await picker.select({
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
        maxSelectNumber: 1
      });
      if (result.photoUris.length === 0) {
        return;
      }
      const uri: string = result.photoUris[0];
      const file: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      try {
        const stat: fileIo.Stat = fileIo.statSync(file.fd);
        if (stat.size > AVATAR_MAX_BYTES) {
          this.message = '图片过大，请选择 10MB 以内的图片';
          this.messageOk = false;
          return;
        }
        const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
        fileIo.readSync(file.fd, buffer);
        await this.uploadAvatar(new Uint8Array(buffer));
      } finally {
        fileIo.closeSync(file);
      }
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'pickAvatar failed: %{public}s', JSON.stringify(err));
      this.message = '选择图片失败';
      this.messageOk = false;
    }
  }

  private async uploadAvatar(data: Uint8Array): Promise<void> {
    if (this.savedUser === undefined) {
      return;
    }
    this.avatarBusy = true;
    this.message = '正在上传头像…';
    this.messageOk = true;
    try {
      const objectKey: string =
        `app/avatars/${this.savedUser.username}_${Date.now()}.jpg`;
      const url: string = await this.ossSvc.uploadBytes(this.savedUser.token, data, objectKey);
      this.avatarUrl = url;
      const profile: UserProfile = {
        username: this.savedUser.username,
        nickname: this.nickname.trim(),
        avatarUrl: url,
        gender: this.gender,
        birthday: this.birthday,
        email: this.email
      };
      const ok: boolean = await this.authSvc.updateProfile(getContext(this), profile);
      this.message = ok ? '头像已更新' : '头像已上传，保存资料失败，请重试';
      this.messageOk = ok;
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'uploadAvatar failed: %{public}s', JSON.stringify(err));
      this.message = '头像上传失败，请检查网络';
      this.messageOk = false;
    }
    this.avatarBusy = false;
  }

  async doLogout(): Promise<void> {
    await this.authSvc.logout(getContext(this));
    this.savedUser = undefined;
    this.username = '';
    this.password = '';
    this.accountName = '';
    this.nickname = '';
    this.avatarUrl = '';
    this.gender = '保密';
    this.birthday = '';
    this.email = '';
    this.profileLoaded = false;
    this.bindOpen = false;
    this.codeLoginMode = false;
    this.pwdOpen = false;
    this.pwdVerified = false;
    this.pwdResetOpen = false;
    this.oldPassword = '';
    this.newPassword = '';
    this.newPassword2 = '';
    this.pwdResetEmail = '';
    this.pwdResetCode = '';
    this.pwdResetNew = '';
    this.regOpen = false;
    this.regEmail = '';
    this.regCode = '';
    this.regPassword = '';
    this.regPassword2 = '';
    this.fgOpen = false;
    this.fgEmail = '';
    this.fgCode = '';
    this.fgNewPassword = '';
    this.message = '已退出登录';
    this.messageOk = true;
  }

  private pickBirthday(): void {
    DatePickerDialog.show({
      start: new Date('1920-01-01'),
      end: new Date(),
      selected: this.birthday !== '' ? new Date(this.birthday) : new Date('2000-01-01'),
      onDateAccept: (value: Date) => {
        this.birthday = `${value.getFullYear()}-${pad2(value.getMonth() + 1)}-${pad2(value.getDate())}`;
      }
    });
  }

  @Builder
  sectionLabel(text: string) {
    Text(text)
      .fontSize(13)
      .fontColor(COLOR_TEXT_SECONDARY)
      .width('100%')
      .margin({ top: 4 })
  }

  @Builder
  avatarView(size: number) {
    if (this.avatarUrl.startsWith('http')) {
      Image(this.avatarUrl)
        .width(size)
        .height(size)
        .borderRadius(size / 2)
        .objectFit(ImageFit.Cover)
        .alt($r('app.media.startIcon'))
    } else {
      Text(this.avatarUrl !== '' ? this.avatarUrl : (this.savedUser === undefined ? '游' : this.savedUser.username.substring(0, 1)))
        .fontSize(size * 0.45)
        .fontWeight(FontWeight.Medium)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .width(size)
        .height(size)
        .borderRadius(size / 2)
        .backgroundColor(COLOR_PRIMARY)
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
        Text('账号')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827')
          .layoutWeight(1)
      }
      .width('100%')

      if (this.savedUser !== undefined) {
        Scroll() {
          Column({ space: 14 }) {
            // ===== 头像 =====
            Column({ space: 10 }) {
              this.avatarView(88)
              Button(this.avatarBusy ? '上传中…' : '📷 从本地相册选择')
                .fontSize(13)
                .height(34)
                .backgroundColor(COLOR_UNSELECTED)
                .fontColor('#111827')
                .enabled(!this.avatarBusy)
                .onClick(() => {
                  this.pickAvatarFromGallery();
                })
              Text('或选择预设头像')
                .fontSize(12)
                .fontColor(COLOR_TEXT_TERTIARY)
              Scroll() {
                Row({ space: 10 }) {
                  ForEach(AVATAR_CHOICES, (emoji: string) => {
                    Text(emoji)
                      .fontSize(24)
                      .width(44)
                      .height(44)
                      .textAlign(TextAlign.Center)
                      .borderRadius(22)
                      .backgroundColor(this.avatarUrl === emoji ? '#E8EEF9' : '#F2F4F7')
                      .border({
                        width: this.avatarUrl === emoji ? 2 : 0,
                        color: COLOR_PRIMARY
                      })
                      .onClick(() => {
                        this.avatarUrl = emoji;
                      })
                  }, (emoji: string) => `${emoji}-${this.avatarUrl === emoji}`)
                }
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center)

            // ===== 昵称 =====
            Column({ space: 6 }) {
              this.sectionLabel('昵称')
              TextInput({ placeholder: '请输入昵称', text: this.nickname })
                .width('100%')
                .height(44)
                .onChange((value: string) => {
                  this.nickname = value;
                })
            }
            .width('100%')

            // ===== 用户账号（登录用）=====
            Column({ space: 6 }) {
              this.sectionLabel('用户账号（登录时输入的账号）')
              TextInput({ placeholder: '请输入用户账号（2-32 位）', text: this.accountName })
                .width('100%')
                .height(44)
                .onChange((value: string) => {
                  this.accountName = value;
                })
            }
            .width('100%')

            // ===== 性别 =====
            Column({ space: 6 }) {
              this.sectionLabel('性别')
              Row({ space: 10 }) {
                ForEach(GENDER_CHOICES, (option: string) => {
                  Text(option)
                    .fontSize(14)
                    .fontColor(this.gender === option ? '#FFFFFF' : COLOR_TEXT_SECONDARY)
                    .height(36)
                    .textAlign(TextAlign.Center)
                    .padding({ left: 18, right: 18 })
                    .borderRadius(999)
                    .backgroundColor(this.gender === option ? COLOR_PRIMARY : COLOR_UNSELECTED)
                    .onClick(() => {
                      this.gender = option;
                    })
                }, (option: string) => option)
              }
              .width('100%')
            }
            .width('100%')

            // ===== 生日 =====
            Column({ space: 6 }) {
              this.sectionLabel('生日')
              Row({ space: 10 }) {
                Text(this.birthday !== '' ? this.birthday : '未设置')
                  .fontSize(15)
                  .fontColor(this.birthday !== '' ? '#111827' : COLOR_TEXT_TERTIARY)
                  .layoutWeight(1)
                Button('选择日期')
                  .fontSize(13)
                  .height(34)
                  .backgroundColor(COLOR_UNSELECTED)
                  .fontColor('#111827')
                  .onClick(() => {
                    this.pickBirthday();
                  })
              }
              .width('100%')
            }
            .width('100%')

            // ===== 邮箱（验证码绑定，可用于登录）=====
            Column({ space: 6 }) {
              this.sectionLabel('邮箱')
              Row({ space: 10 }) {
                Text(this.email !== '' ? this.email : '未绑定')
                  .fontSize(15)
                  .fontColor(this.email !== '' ? '#111827' : COLOR_TEXT_TERTIARY)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Button(this.email !== '' ? '更换绑定' : '绑定邮箱')
                  .fontSize(13)
                  .height(34)
                  .backgroundColor(COLOR_UNSELECTED)
                  .fontColor('#111827')
                  .onClick(() => {
                    this.bindOpen = !this.bindOpen;
                    this.bindEmailInput = '';
                    this.bindCode = '';
                  })
              }
              .width('100%')
              if (this.bindOpen) {
                TextInput({ placeholder: '请输入邮箱地址', text: this.bindEmailInput })
                  .width('100%')
                  .height(44)
                  .onChange((value: string) => {
                    this.bindEmailInput = value;
                  })
                Row({ space: 10 }) {
                  TextInput({ placeholder: '验证码', text: this.bindCode })
                    .height(44)
                    .layoutWeight(1)
                    .onChange((value: string) => {
                      this.bindCode = value;
                    })
                  Button(this.bindCountdown > 0 ? `${this.bindCountdown}s` : '发送验证码')
                    .fontSize(13)
                    .height(40)
                    .backgroundColor(this.bindCountdown > 0 ? '#E5E7EB' : COLOR_PRIMARY)
                    .fontColor(this.bindCountdown > 0 ? COLOR_TEXT_TERTIARY : '#FFFFFF')
                    .enabled(this.bindCountdown <= 0)
                    .onClick(() => {
                      this.sendCodeForBind();
                    })
                }
                .width('100%')
                Button(this.bindBusy ? '绑定中…' : '确认绑定')
                  .width('100%')
                  .height(40)
                  .fontSize(14)
                  .backgroundColor(COLOR_PRIMARY)
                  .enabled(!this.bindBusy)
                  .onClick(() => {
                    this.confirmBindEmail();
                  })
                Text('绑定后可使用邮箱验证码登录')
                  .fontSize(12)
                  .fontColor(COLOR_TEXT_TERTIARY)
              }
            }
            .width('100%')

            // ===== 密码 =====
            Column({ space: 6 }) {
              this.sectionLabel('密码')
              Row({ space: 10 }) {
                Text('已设置密码')
                  .fontSize(15)
                  .fontColor(COLOR_TEXT_TERTIARY)
                  .layoutWeight(1)
                Button('修改密码')
                  .fontSize(13)
                  .height(34)
                  .backgroundColor(COLOR_UNSELECTED)
                  .fontColor('#111827')
                  .onClick(() => {
                    this.pwdOpen = !this.pwdOpen;
                    this.pwdVerified = false;
                    this.pwdResetOpen = false;
                    this.oldPassword = '';
                    this.newPassword = '';
                    this.newPassword2 = '';
                    this.message = '';
                  })
              }
              .width('100%')
              if (this.pwdOpen && !this.pwdResetOpen) {
                if (!this.pwdVerified) {
                  TextInput({ placeholder: '原密码', text: this.oldPassword })
                    .width('100%')
                    .height(44)
                    .type(InputType.Password)
                    .onChange((value: string) => {
                      this.oldPassword = value;
                    })
                  Row({ space: 12 }) {
                    Blank()
                    Text('忘记密码？')
                      .fontSize(13)
                      .fontColor(COLOR_PRIMARY)
                      .onClick(() => {
                        this.pwdResetOpen = true;
                        this.pwdResetEmail = this.email;
                        this.message = '';
                      })
                  }
                  .width('100%')
                  Button(this.pwdBusy ? '验证中…' : '下一步')
                    .width('100%')
                    .height(40)
                    .fontSize(14)
                    .backgroundColor(COLOR_PRIMARY)
                    .enabled(!this.pwdBusy)
                    .onClick(() => {
                      this.verifyOldPwd();
                    })
                } else {
                  TextInput({ placeholder: '新密码（至少 6 位）', text: this.newPassword })
                    .width('100%')
                    .height(44)
                    .type(InputType.Password)
                    .onChange((value: string) => {
                      this.newPassword = value;
                    })
                  TextInput({ placeholder: '再次输入新密码', text: this.newPassword2 })
                    .width('100%')
                    .height(44)
                    .type(InputType.Password)
                    .onChange((value: string) => {
                      this.newPassword2 = value;
                    })
                  Button(this.pwdBusy ? '提交中…' : '确认修改')
                    .width('100%')
                    .height(40)
                    .fontSize(14)
                    .backgroundColor(COLOR_PRIMARY)
                    .enabled(!this.pwdBusy)
                    .onClick(() => {
                      this.confirmChangePwd();
                    })
                }
              }
              if (this.pwdResetOpen) {
                Text('通过绑定邮箱验证码重置密码')
                  .fontSize(12)
                  .fontColor(COLOR_TEXT_TERTIARY)
                  .width('100%')
                TextInput({ placeholder: '邮箱地址', text: this.pwdResetEmail })
                  .width('100%')
                  .height(44)
                  .onChange((value: string) => {
                    this.pwdResetEmail = value;
                  })
                Row({ space: 10 }) {
                  TextInput({ placeholder: '验证码', text: this.pwdResetCode })
                    .height(44)
                    .layoutWeight(1)
                    .onChange((value: string) => {
                      this.pwdResetCode = value;
                    })
                  Button(this.resetCountdown > 0 ? `${this.resetCountdown}s` : '发送验证码')
                    .fontSize(13)
                    .height(40)
                    .backgroundColor(this.resetCountdown > 0 ? '#E5E7EB' : COLOR_PRIMARY)
                    .fontColor(this.resetCountdown > 0 ? COLOR_TEXT_TERTIARY : '#FFFFFF')
                    .enabled(this.resetCountdown <= 0)
                    .onClick(() => {
                      this.sendCodeForPwdReset();
                    })
                }
                .width('100%')
                TextInput({ placeholder: '新密码（至少 6 位）', text: this.pwdResetNew })
                  .width('100%')
                  .height(44)
                  .type(InputType.Password)
                  .onChange((value: string) => {
                    this.pwdResetNew = value;
                  })
                Button(this.pwdResetBusy ? '重置中…' : '重置密码')
                  .width('100%')
                  .height(40)
                  .fontSize(14)
                  .backgroundColor(COLOR_PRIMARY)
                  .enabled(!this.pwdResetBusy)
                  .onClick(() => {
                    this.confirmPwdReset();
                  })
                Text('返回修改密码')
                  .fontSize(12)
                  .fontColor(COLOR_PRIMARY)
                  .width('100%')
                  .onClick(() => {
                    this.pwdResetOpen = false;
                    this.message = '';
                  })
              }
            }
            .width('100%')

            // ===== 保存 =====
            Button(this.savingProfile ? '保存中…' : '保存资料')
              .width('100%')
              .height(44)
              .fontSize(16)
              .backgroundColor(COLOR_PRIMARY)
              .enabled(!this.savingProfile)
              .margin({ top: 4 })
              .onClick(() => {
                this.saveProfile();
              })

            // ===== 账号信息 =====
            Column({ space: 8 }) {
              Row() {
                Text('用户名')
                  .fontSize(13)
                  .fontColor(COLOR_TEXT_SECONDARY)
                Blank()
                Text(this.savedUser.username)
                  .fontSize(13)
                  .fontColor('#111827')
              }
              .width('100%')
              if (!this.profileLoaded) {
                Text('资料加载中…')
                  .fontSize(12)
                  .fontColor(COLOR_TEXT_TERTIARY)
              }
              Text('JWT 已通过 AES-256-GCM 加密存储于本地')
                .fontSize(12)
                .fontColor(COLOR_TEXT_TERTIARY)
            }
            .width('100%')
            .padding(16)
            .backgroundColor('#F9FAFB')
            .borderRadius(12)
            .alignItems(HorizontalAlign.Start)

            Button('退出登录')
              .width('100%')
              .height(42)
              .fontSize(15)
              .backgroundColor(COLOR_UNSELECTED)
              .fontColor(COLOR_DANGER)
              .onClick(() => {
                this.doLogout();
              })
          }
          .width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
      } else {
        Scroll() {
          Column({ space: 16 }) {
            // ===== 登录方式切换 =====
            Row({ space: 10 }) {
              Text('密码登录')
                .fontSize(14)
                .fontColor(!this.codeLoginMode ? '#FFFFFF' : COLOR_TEXT_SECONDARY)
                .height(36)
                .textAlign(TextAlign.Center)
                .padding({ left: 18, right: 18 })
                .borderRadius(999)
                .backgroundColor(!this.codeLoginMode ? COLOR_PRIMARY : COLOR_UNSELECTED)
                .onClick(() => {
                  this.codeLoginMode = false;
                  this.message = '';
                })
              Text('邮箱验证码登录')
                .fontSize(14)
                .fontColor(this.codeLoginMode ? '#FFFFFF' : COLOR_TEXT_SECONDARY)
                .height(36)
                .textAlign(TextAlign.Center)
                .padding({ left: 18, right: 18 })
                .borderRadius(999)
                .backgroundColor(this.codeLoginMode ? COLOR_PRIMARY : COLOR_UNSELECTED)
                .onClick(() => {
                  this.codeLoginMode = true;
                  this.message = '';
                })
            }
            .width('100%')

            if (this.codeLoginMode) {
              // ===== 邮箱验证码登录 =====
              TextInput({ placeholder: '邮箱地址', text: this.codeLoginEmail })
                .width('100%')
                .height(44)
                .onChange((value: string) => {
                  this.codeLoginEmail = value;
                })

              Row({ space: 10 }) {
                TextInput({ placeholder: '验证码', text: this.codeLoginCode })
                  .height(44)
                  .layoutWeight(1)
                  .onChange((value: string) => {
                    this.codeLoginCode = value;
                  })
                Button(this.loginCountdown > 0 ? `${this.loginCountdown}s` : '发送验证码')
                  .fontSize(13)
                  .height(40)
                  .backgroundColor(this.loginCountdown > 0 ? '#E5E7EB' : COLOR_PRIMARY)
                  .fontColor(this.loginCountdown > 0 ? COLOR_TEXT_TERTIARY : '#FFFFFF')
                  .enabled(this.loginCountdown <= 0)
                  .onClick(() => {
                    this.sendCodeForLogin();
                  })
              }
              .width('100%')

              Button(this.codeLoginBusy ? '登录中…' : '登录')
                .width('100%')
                .height(44)
                .fontSize(16)
                .backgroundColor(COLOR_PRIMARY)
                .enabled(!this.codeLoginBusy)
                .onClick(() => {
                  this.submitCodeLogin();
                })

              Text('需先在账号页绑定邮箱后，才能使用验证码登录')
                .fontSize(12)
                .fontColor(COLOR_TEXT_TERTIARY)
            } else {
              // ===== 密码登录 / 邮箱注册 / 忘记密码 =====
              if (this.regOpen) {
                // ===== 邮箱注册面板 =====
                Text('邮箱注册新账号')
                  .fontSize(15)
                  .fontColor(COLOR_TEXT_SECONDARY)
                  .width('100%')

                TextInput({ placeholder: '邮箱地址', text: this.regEmail })
                  .width('100%')
                  .height(44)
                  .onChange((value: string) => {
                    this.regEmail = value;
                  })

                Row({ space: 10 }) {
                  TextInput({ placeholder: '验证码', text: this.regCode })
                    .height(44)
                    .layoutWeight(1)
                    .onChange((value: string) => {
                      this.regCode = value;
                    })
                  Button(this.regCountdown > 0 ? `${this.regCountdown}s` : '发送验证码')
                    .fontSize(13)
                    .height(40)
                    .backgroundColor(this.regCountdown > 0 ? '#E5E7EB' : COLOR_PRIMARY)
                    .fontColor(this.regCountdown > 0 ? COLOR_TEXT_TERTIARY : '#FFFFFF')
                    .enabled(this.regCountdown <= 0)
                    .onClick(() => {
                      this.sendCodeForReg();
                    })
                }
                .width('100%')

                TextInput({ placeholder: '设置密码（至少 6 位）', text: this.regPassword })
                  .width('100%')
                  .height(44)
                  .type(InputType.Password)
                  .onChange((value: string) => {
                    this.regPassword = value;
                  })

                TextInput({ placeholder: '再次输入密码', text: this.regPassword2 })
                  .width('100%')
                  .height(44)
                  .type(InputType.Password)
                  .onChange((value: string) => {
                    this.regPassword2 = value;
                  })

                Button(this.regBusy ? '注册中…' : '注册并登录')
                  .width('100%')
                  .height(44)
                  .fontSize(16)
                  .backgroundColor(COLOR_PRIMARY)
                  .enabled(!this.regBusy)
                  .onClick(() => {
                    this.confirmRegister();
                  })

                Text('返回登录')
                  .fontSize(13)
                  .fontColor(COLOR_PRIMARY)
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .onClick(() => {
                    this.regOpen = false;
                    this.message = '';
                  })

                Text('用户名将根据邮箱自动生成')
                  .fontSize(12)
                  .fontColor(COLOR_TEXT_TERTIARY)
              } else if (this.fgOpen) {
                // ===== 忘记密码面板 =====
                Text('重置密码')
                  .fontSize(15)
                  .fontColor(COLOR_TEXT_SECONDARY)
                  .width('100%')

                TextInput({ placeholder: '注册时使用的邮箱地址', text: this.fgEmail })
                  .width('100%')
                  .height(44)
                  .onChange((value: string) => {
                    this.fgEmail = value;
                  })

                Row({ space: 10 }) {
                  TextInput({ placeholder: '验证码', text: this.fgCode })
                    .height(44)
                    .layoutWeight(1)
                    .onChange((value: string) => {
                      this.fgCode = value;
                    })
                  Button(this.fgCountdown > 0 ? `${this.fgCountdown}s` : '发送验证码')
                    .fontSize(13)
                    .height(40)
                    .backgroundColor(this.fgCountdown > 0 ? '#E5E7EB' : COLOR_PRIMARY)
                    .fontColor(this.fgCountdown > 0 ? COLOR_TEXT_TERTIARY : '#FFFFFF')
                    .enabled(this.fgCountdown <= 0)
                    .onClick(() => {
                      this.sendCodeForFg();
                    })
                }
                .width('100%')

                TextInput({ placeholder: '新密码（至少 6 位）', text: this.fgNewPassword })
                  .width('100%')
                  .height(44)
                  .type(InputType.Password)
                  .onChange((value: string) => {
                    this.fgNewPassword = value;
                  })

                Button(this.fgBusy ? '重置中…' : '重置密码')
                  .width('100%')
                  .height(44)
                  .fontSize(16)
                  .backgroundColor(COLOR_PRIMARY)
                  .enabled(!this.fgBusy)
                  .onClick(() => {
                    this.confirmFgReset();
                  })

                Text('返回登录')
                  .fontSize(13)
                  .fontColor(COLOR_PRIMARY)
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .onClick(() => {
                    this.fgOpen = false;
                    this.message = '';
                  })
              } else {
                // ===== 密码登录 =====
                Text('登录云端账号')
                  .fontSize(15)
                  .fontColor(COLOR_TEXT_SECONDARY)
                  .width('100%')

                TextInput({ placeholder: '用户名或邮箱', text: this.username })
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
                  Text('注册账号')
                    .fontSize(13)
                    .fontColor(COLOR_PRIMARY)
                    .onClick(() => {
                      this.regOpen = true;
                      this.fgOpen = false;
                      this.message = '';
                    })
                  Blank()
                  Text('忘记密码')
                    .fontSize(13)
                    .fontColor(COLOR_PRIMARY)
                    .onClick(() => {
                      this.fgOpen = true;
                      this.regOpen = false;
                      this.message = '';
                    })
                }
                .width('100%')

                Button(this.busy ? '处理中…' : '登录')
                  .width('100%')
                  .height(44)
                  .fontSize(16)
                  .backgroundColor(COLOR_PRIMARY)
                  .enabled(!this.busy)
                  .onClick(() => {
                    this.submit();
                  })

                Text('演示账号 demo / huanghe2026')
                  .fontSize(12)
                  .fontColor(COLOR_TEXT_TERTIARY)
                  .width('100%')
                  .textAlign(TextAlign.Center)
              }
            }
          }
          .width('100%')
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .align(Alignment.Top)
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
