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

export type AuthResult = 'ok' | 'conflict' | 'badCredentials' | 'invalidInput' | 'networkError';

export interface SavedUser {
  username: string;
  token: string;
}

interface TokenRaw {
  token?: string;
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
      await this.saveToken(context, username, parsed.token);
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
    await this.prefs!.flush();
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
