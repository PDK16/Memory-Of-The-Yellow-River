import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { preferences } from '@kit.ArkData';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SERVER_BASE } from '../common/constants/Constants';

const TAG = 'AuthService';

/** AES-256 密钥种子与 GCM 附加认证数据（演示级固定值，正式版应接入 HUKS/Asset 存储） */
const KEY_SECRET: string = 'hhjy#2026#jwt#key#seed';
const GCM_AAD: string = 'hhjy-auth-aad';
const IV_LEN: number = 12;
const TAG_LEN: number = 16;
const STORE_NAME: string = 'auth_store';
const KEY_TOKEN_BOX: string = 'token_box';
const KEY_USERNAME: string = 'username';
const KEY_PROFILE_CACHE: string = 'profile_cache';

export type AuthResult = 'ok' | 'conflict' | 'badCredentials' | 'invalidInput' | 'networkError';

export interface SavedUser {
  username: string;
  token: string;
}

export interface UserProfile {
  username: string;
  nickname: string;
  avatarUrl: string;
  gender: string;
  birthday: string;
  email: string;
}

export interface EmailSendResult {
  ok: boolean;
  devCode: string;
  reason: string;
}

interface TokenRaw {
  token?: string;
}

interface ProfileRaw {
  username?: string;
  nickname?: string | null;
  avatar_url?: string | null;
  gender?: string | null;
  birthday?: string | null;
  email?: string | null;
}

interface EmailSendRaw {
  sent?: boolean;
  dev_code?: string | null;
}

interface ErrorDetail {
  detail?: string;
}

function stringToBytes(text: string): Uint8Array {
  const out: Uint8Array = new Uint8Array(text.length);
  for (let i = 0; i < text.length; i++) {
    out[i] = text.charCodeAt(i) & 0xFF;
  }
  return out;
}

function bytesToString(bytes: Uint8Array): string {
  let text: string = '';
  for (let i = 0; i < bytes.length; i++) {
    text += String.fromCharCode(bytes[i]);
  }
  return text;
}

function toBlob(bytes: Uint8Array): cryptoFramework.DataBlob {
  const blob: cryptoFramework.DataBlob = { data: bytes };
  return blob;
}

/**
 * 账号服务：注册 / 登录 / 退出，JWT 以 AES-256-GCM 加密后落盘
 * （preferences 中只存 base64(iv||cipher||tag)，不落明文）。
 */
export class AuthService {
  private prefs: preferences.Preferences | null = null;
  private symKey: cryptoFramework.SymKey | null = null;
  private base64: util.Base64Helper = new util.Base64Helper();

  async ensureReady(context: common.Context): Promise<void> {
    if (this.prefs === null) {
      this.prefs = await preferences.getPreferences(context, STORE_NAME);
    }
    if (this.symKey === null) {
      const md: cryptoFramework.Md = cryptoFramework.createMd('SHA256');
      md.updateSync(toBlob(stringToBytes(KEY_SECRET)));
      const digest: cryptoFramework.DataBlob = md.digestSync();
      const generator: cryptoFramework.SymKeyGenerator = cryptoFramework.createSymKeyGenerator('AES256');
      this.symKey = await generator.convertKey(toBlob(digest.data));
    }
  }

  async register(context: common.Context, username: string, password: string): Promise<AuthResult> {
    if (username.length < 2 || username.length > 32 || password.length < 6 || password.length > 72) {
      return 'invalidInput';
    }
    const body: string = JSON.stringify({ username: username, password: password });
    const resp: http.HttpResponse | undefined = await this.postJson('/auth/register', body);
    if (resp === undefined) {
      return 'networkError';
    }
    if (resp.responseCode === 201) {
      return 'ok';
    }
    if (resp.responseCode === 409) {
      return 'conflict';
    }
    if (resp.responseCode === 400) {
      return 'invalidInput';
    }
    return 'networkError';
  }

  async login(context: common.Context, username: string, password: string): Promise<AuthResult> {
    const body: string = JSON.stringify({ username: username, password: password });
    const resp: http.HttpResponse | undefined = await this.postJson('/auth/login', body);
    if (resp === undefined) {
      return 'networkError';
    }
    if (resp.responseCode !== 200) {
      return resp.responseCode === 401 ? 'badCredentials' : 'networkError';
    }
    try {
      const parsed: TokenRaw = JSON.parse(resp.result as string) as TokenRaw;
      if (typeof parsed.token !== 'string' || parsed.token === '') {
        return 'networkError';
      }
      let nameToSave: string = username;
      if (username.indexOf('@') >= 0) {
        // 使用邮箱登录时，取服务器上的真实用户名保存
        const meResp: http.HttpResponse | undefined =
          await this.requestJson('/auth/me', http.RequestMethod.GET, parsed.token, '');
        if (meResp !== undefined && meResp.responseCode === 200) {
          const meRaw: ProfileRaw = JSON.parse(meResp.result as string) as ProfileRaw;
          if (typeof meRaw.username === 'string' && meRaw.username !== '') {
            nameToSave = meRaw.username;
          }
        }
      }
      await this.saveToken(context, nameToSave, parsed.token);
      return 'ok';
    } catch (error) {
      hilog.warn(0x0000, TAG, 'login parse failed: %{public}s', JSON.stringify(error));
      return 'networkError';
    }
  }

  async logout(context: common.Context): Promise<void> {
    if (this.prefs === null) {
      await this.ensureReady(context);
    }
    this.prefs!.deleteSync(KEY_TOKEN_BOX);
    this.prefs!.deleteSync(KEY_USERNAME);
    this.prefs!.deleteSync(KEY_PROFILE_CACHE);
    await this.prefs!.flush();
  }

  /** 拉取云端资料；网络失败时回退到本地缓存。未登录返回 undefined。 */
  async fetchProfile(context: common.Context): Promise<UserProfile | undefined> {
    const saved: SavedUser | undefined = await this.loadSaved(context);
    if (saved === undefined) {
      return undefined;
    }
    const resp: http.HttpResponse | undefined =
      await this.requestJson('/auth/me', http.RequestMethod.GET, saved.token, '');
    if (resp === undefined || resp.responseCode !== 200) {
      const cached: UserProfile | undefined = this.loadCachedProfile();
      if (cached !== undefined) {
        return cached;
      }
      return {
        username: saved.username,
        nickname: '',
        avatarUrl: '',
        gender: '保密',
        birthday: '',
        email: ''
      };
    }
    try {
      const raw: ProfileRaw = JSON.parse(resp.result as string) as ProfileRaw;
      const profile: UserProfile = {
        username: typeof raw.username === 'string' ? raw.username : saved.username,
        nickname: typeof raw.nickname === 'string' ? raw.nickname : '',
        avatarUrl: typeof raw.avatar_url === 'string' ? raw.avatar_url : '',
        gender: typeof raw.gender === 'string' ? raw.gender : '保密',
        birthday: typeof raw.birthday === 'string' ? raw.birthday : '',
        email: typeof raw.email === 'string' ? raw.email : ''
      };
      this.cacheProfile(profile);
      return profile;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'fetchProfile parse failed: %{public}s', JSON.stringify(error));
      return undefined;
    }
  }

  /** 更新云端资料，成功返回 true。 */
  async updateProfile(context: common.Context, profile: UserProfile): Promise<boolean> {
    const saved: SavedUser | undefined = await this.loadSaved(context);
    if (saved === undefined) {
      return false;
    }
    const payload: Record<string, string | null> = {
      'nickname': profile.nickname,
      'avatar_url': profile.avatarUrl,
      'gender': profile.gender,
      'birthday': profile.birthday === '' ? null : profile.birthday
    };
    const body: string = JSON.stringify(payload);
    const resp: http.HttpResponse | undefined =
      await this.requestJson('/auth/profile', http.RequestMethod.PUT, saved.token, body);
    if (resp === undefined || resp.responseCode !== 200) {
      hilog.warn(0x0000, TAG, 'updateProfile failed, code=%{public}d',
        resp === undefined ? -1 : resp.responseCode);
      return false;
    }
    this.cacheProfile(profile);
    return true;
  }

  /** 发送邮箱验证码。ok=true 时 devCode 为开发模式回传的验证码（可能为空）。 */
  async sendEmailCode(email: string): Promise<EmailSendResult> {
    const body: string = JSON.stringify({ email: email });
    const resp: http.HttpResponse | undefined = await this.postJson('/auth/email/send', body);
    if (resp === undefined) {
      return { ok: false, devCode: '', reason: '网络异常，请稍后重试' };
    }
    if (resp.responseCode !== 200) {
      return { ok: false, devCode: '', reason: this.errorDetail(resp) };
    }
    try {
      const raw: EmailSendRaw = JSON.parse(resp.result as string) as EmailSendRaw;
      const devCode: string = typeof raw.dev_code === 'string' ? raw.dev_code : '';
      return { ok: true, devCode: devCode, reason: '' };
    } catch (error) {
      return { ok: false, devCode: '', reason: '响应解析失败' };
    }
  }

  /** 邮箱验证码登录，成功返回空串，失败返回错误信息。 */
  async emailLogin(context: common.Context, email: string, code: string): Promise<string> {
    const body: string = JSON.stringify({ email: email, code: code });
    const resp: http.HttpResponse | undefined = await this.postJson('/auth/email/login', body);
    if (resp === undefined) {
      return '网络异常，请确认服务器可达后重试';
    }
    if (resp.responseCode !== 200) {
      return this.errorDetail(resp);
    }
    try {
      const parsed: TokenRaw = JSON.parse(resp.result as string) as TokenRaw;
      if (typeof parsed.token !== 'string' || parsed.token === '') {
        return '响应解析失败';
      }
      const token: string = parsed.token;
      const meResp: http.HttpResponse | undefined =
        await this.requestJson('/auth/me', http.RequestMethod.GET, token, '');
      let username: string = 'user';
      if (meResp !== undefined && meResp.responseCode === 200) {
        const meRaw: ProfileRaw = JSON.parse(meResp.result as string) as ProfileRaw;
        if (typeof meRaw.username === 'string' && meRaw.username !== '') {
          username = meRaw.username;
        }
      }
      await this.saveToken(context, username, token);
      return '';
    } catch (error) {
      hilog.warn(0x0000, TAG, 'emailLogin parse failed: %{public}s', JSON.stringify(error));
      return '登录失败，请重试';
    }
  }

  /** 绑定邮箱，成功返回空串，失败返回错误信息。 */
  async bindEmail(context: common.Context, email: string, code: string): Promise<string> {
    const saved: SavedUser | undefined = await this.loadSaved(context);
    if (saved === undefined) {
      return '请先登录账号';
    }
    const body: string = JSON.stringify({ email: email, code: code });
    const resp: http.HttpResponse | undefined =
      await this.requestJson('/auth/email/bind', http.RequestMethod.POST, saved.token, body);
    if (resp === undefined) {
      return '网络异常，请稍后重试';
    }
    if (resp.responseCode !== 200) {
      return this.errorDetail(resp);
    }
    return '';
  }

  /** 修改登录用户名，成功返回空串（同时更新本地保存的用户名）。 */
  async updateUsername(context: common.Context, newUsername: string): Promise<string> {
    const saved: SavedUser | undefined = await this.loadSaved(context);
    if (saved === undefined) {
      return '请先登录账号';
    }
    const body: string = JSON.stringify({ username: newUsername });
    const resp: http.HttpResponse | undefined =
      await this.requestJson('/auth/username', http.RequestMethod.PUT, saved.token, body);
    if (resp === undefined) {
      return '网络异常，请稍后重试';
    }
    if (resp.responseCode !== 200) {
      return this.errorDetail(resp);
    }
    await this.saveToken(context, newUsername, saved.token);
    return '';
  }

  /** 验证原密码是否正确，正确返回空串。 */
  async verifyOldPassword(context: common.Context, oldPassword: string): Promise<string> {
    const saved: SavedUser | undefined = await this.loadSaved(context);
    if (saved === undefined) {
      return '请先登录账号';
    }
    const body: string = JSON.stringify({ old_password: oldPassword });
    const resp: http.HttpResponse | undefined =
      await this.requestJson('/auth/password/verify', http.RequestMethod.POST, saved.token, body);
    if (resp === undefined) {
      return '网络异常，请稍后重试';
    }
    if (resp.responseCode !== 200) {
      return this.errorDetail(resp);
    }
    return '';
  }

  /** 修改密码（需原密码），成功返回空串。 */
  async changePassword(context: common.Context, oldPassword: string,
    newPassword: string): Promise<string> {
    const saved: SavedUser | undefined = await this.loadSaved(context);
    if (saved === undefined) {
      return '请先登录账号';
    }
    const body: string = JSON.stringify({ old_password: oldPassword, new_password: newPassword });
    const resp: http.HttpResponse | undefined =
      await this.requestJson('/auth/password/change', http.RequestMethod.POST, saved.token, body);
    if (resp === undefined) {
      return '网络异常，请稍后重试';
    }
    if (resp.responseCode !== 200) {
      return this.errorDetail(resp);
    }
    return '';
  }

  /** 通过邮箱验证码重置密码（无需登录），成功返回空串。 */
  async resetPassword(email: string, code: string, newPassword: string): Promise<string> {
    const body: string = JSON.stringify({ email: email, code: code, new_password: newPassword });
    const resp: http.HttpResponse | undefined = await this.postJson('/auth/password/reset', body);
    if (resp === undefined) {
      return '网络异常，请稍后重试';
    }
    if (resp.responseCode !== 200) {
      return this.errorDetail(resp);
    }
    return '';
  }

  /** 邮箱验证码注册账号（自动生成用户名），成功返回空串。 */
  async registerByEmail(email: string, code: string, password: string): Promise<string> {
    const body: string = JSON.stringify({ email: email, code: code, password: password });
    const resp: http.HttpResponse | undefined = await this.postJson('/auth/email/register', body);
    if (resp === undefined) {
      return '网络异常，请稍后重试';
    }
    if (resp.responseCode !== 201 && resp.responseCode !== 200) {
      return this.errorDetail(resp);
    }
    return '';
  }

  private errorDetail(resp: http.HttpResponse): string {
    try {
      const parsed: ErrorDetail = JSON.parse(resp.result as string) as ErrorDetail;
      if (typeof parsed.detail === 'string' && parsed.detail !== '') {
        return parsed.detail;
      }
    } catch (error) {
      // fallthrough
    }
    return '操作失败，请稍后重试';
  }

  private cacheProfile(profile: UserProfile): void {
    if (this.prefs !== null) {
      this.prefs.putSync(KEY_PROFILE_CACHE, JSON.stringify(profile));
      this.prefs.flush();
    }
  }

  private loadCachedProfile(): UserProfile | undefined {
    if (this.prefs === null) {
      return undefined;
    }
    const raw: preferences.ValueType = this.prefs.getSync(KEY_PROFILE_CACHE, '');
    if (typeof raw !== 'string' || raw === '') {
      return undefined;
    }
    try {
      const parsed: ProfileRaw = JSON.parse(raw) as ProfileRaw;
      const profile: UserProfile = {
        username: typeof parsed.username === 'string' ? parsed.username : '',
        nickname: typeof parsed.nickname === 'string' ? parsed.nickname : '',
        avatarUrl: typeof parsed.avatar_url === 'string' ? parsed.avatar_url : '',
        gender: typeof parsed.gender === 'string' ? parsed.gender : '保密',
        birthday: typeof parsed.birthday === 'string' ? parsed.birthday : '',
        email: typeof parsed.email === 'string' ? parsed.email : ''
      };
      return profile;
    } catch (error) {
      return undefined;
    }
  }

  /** 读取已保存的登录态（解密失败自动清除）。未登录返回 undefined。 */
  async loadSaved(context: common.Context): Promise<SavedUser | undefined> {
    await this.ensureReady(context);
    const rawUsername: preferences.ValueType = this.prefs!.getSync(KEY_USERNAME, '');
    const rawBoxed: preferences.ValueType = this.prefs!.getSync(KEY_TOKEN_BOX, '');
    const username: string = typeof rawUsername === 'string' ? rawUsername : '';
    const boxed: string = typeof rawBoxed === 'string' ? rawBoxed : '';
    if (username === '' || boxed === '') {
      return undefined;
    }
    const token: string = this.decryptToken(boxed);
    if (token === '') {
      hilog.warn(0x0000, TAG, 'token decrypt failed, clear saved auth');
      await this.logout(context);
      return undefined;
    }
    const saved: SavedUser = { username: username, token: token };
    return saved;
  }

  private async saveToken(context: common.Context, username: string, token: string): Promise<void> {
    await this.ensureReady(context);
    try {
      const boxed: string = this.encryptToken(token);
      this.prefs!.putSync(KEY_TOKEN_BOX, boxed);
      this.prefs!.putSync(KEY_USERNAME, username);
      await this.prefs!.flush();
    } catch (error) {
      hilog.error(0x0000, TAG, 'saveToken failed: %{public}s', JSON.stringify(error));
      throw new Error('save token failed');
    }
  }

  private encryptToken(plain: string): string {
    const random: cryptoFramework.Random = cryptoFramework.createRandom();
    const iv: Uint8Array = random.generateRandomSync(IV_LEN).data;
    const spec: cryptoFramework.GcmParamsSpec = {
      algName: 'GcmParamsSpec',
      iv: toBlob(iv),
      aad: toBlob(stringToBytes(GCM_AAD)),
      authTag: toBlob(new Uint8Array(TAG_LEN))
    };
    const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
    cipher.initSync(cryptoFramework.CryptoMode.ENCRYPT_MODE, this.symKey!, spec);
    const out: Uint8Array =
      cipher.doFinalSync(toBlob(stringToBytes(plain))).data;
    const boxed: Uint8Array = new Uint8Array(IV_LEN + out.length);
    boxed.set(iv, 0);
    boxed.set(out, IV_LEN);
    return this.base64.encodeToStringSync(boxed);
  }

  private decryptToken(boxedB64: string): string {
    try {
      const boxed: Uint8Array = this.base64.decodeSync(boxedB64);
      if (boxed.length < IV_LEN + TAG_LEN + 1) {
        return '';
      }
      const iv: Uint8Array = boxed.slice(0, IV_LEN);
      const payload: Uint8Array = boxed.slice(IV_LEN);
      const authTag: Uint8Array = payload.slice(payload.length - TAG_LEN);
      const cipherBytes: Uint8Array = payload.slice(0, payload.length - TAG_LEN);
      const spec: cryptoFramework.GcmParamsSpec = {
        algName: 'GcmParamsSpec',
        iv: toBlob(iv),
        aad: toBlob(stringToBytes(GCM_AAD)),
        authTag: toBlob(authTag)
      };
      const cipher: cryptoFramework.Cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
      cipher.initSync(cryptoFramework.CryptoMode.DECRYPT_MODE, this.symKey!, spec);
      const plain: Uint8Array = cipher.doFinalSync(toBlob(cipherBytes)).data;
      return bytesToString(plain);
    } catch (error) {
      hilog.warn(0x0000, TAG, 'decryptToken failed: %{public}s', JSON.stringify(error));
      return '';
    }
  }

  private async requestJson(path: string, method: http.RequestMethod,
    token: string, body: string): Promise<http.HttpResponse | undefined> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const headers: Record<string, string> = {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${token}`
      };
      const options: http.HttpRequestOptions = {
        method: method,
        header: headers,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 5000,
        readTimeout: 5000
      };
      if (body !== '') {
        options.extraData = body;
      }
      return await client.request(SERVER_BASE + path, options);
    } catch (error) {
      hilog.warn(0x0000, TAG, 'requestJson %{public}s failed: %{public}s', path, JSON.stringify(error));
      return undefined;
    } finally {
      client.destroy();
    }
  }

  private async postJson(path: string, body: string): Promise<http.HttpResponse | undefined> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const headers: Record<string, string> = { 'Content-Type': 'application/json' };
      return await client.request(SERVER_BASE + path, {
        method: http.RequestMethod.POST,
        header: headers,
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 5000,
        readTimeout: 5000
      });
    } catch (error) {
      hilog.warn(0x0000, TAG, 'postJson %{public}s failed: %{public}s', path, JSON.stringify(error));
      return undefined;
    } finally {
      client.destroy();
    }
  }
}
