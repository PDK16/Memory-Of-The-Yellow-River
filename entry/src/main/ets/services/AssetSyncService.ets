import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { SERVER_BASE } from '../common/constants/Constants';

const TAG = 'AssetSyncService';
const HEX_CHARS: string[] = ['0', '1', '2', '3', '4', '5', '6', '7',
  '8', '9', 'a', 'b', 'c', 'd', 'e', 'f'];

export interface SceneAsset {
  sceneUri: string;
  version: number;
  fromCloud: boolean;
}

export interface AssetManifestInfo {
  version: number;
  glbUrl: string;
  geojsonUrl: string;
  md5: string;
  sizeBytes: number;
}

interface AssetManifestRaw {
  version?: number;
  glb_url?: string;
  geojson_url?: string;
  md5?: string;
  size_bytes?: number;
}

interface SceneMetaRaw {
  version?: number;
}

/**
 * 云端 3D 场景资产同步：拉取 manifest → 比对版本 → 下载 glb → md5 校验。
 * 任何网络/校验失败都降级为本地缓存或内置 rawfile，保证离线可用（A-08）。
 */
export class AssetSyncService {
  private sceneDir: string = '';
  private metaPath: string = '';

  private ensureDirs(context: common.Context): void {
    if (this.sceneDir === '') {
      this.sceneDir = context.filesDir + '/scene';
      if (!fileIo.accessSync(this.sceneDir)) {
        fileIo.mkdirSync(this.sceneDir);
      }
      this.metaPath = this.sceneDir + '/scene_meta.json';
    }
  }

  private glbPathFor(version: number): string {
    return this.sceneDir + '/yellow_river_v' + version + '.glb';
  }

  private hasLocalFile(path: string): boolean {
    try {
      return fileIo.accessSync(path);
    } catch (error) {
      hilog.warn(0x0000, TAG, 'accessSync failed: %{public}s', JSON.stringify(error));
      return false;
    }
  }

  private readCachedVersion(): number {
    try {
      if (!fileIo.accessSync(this.metaPath)) {
        return 0;
      }
      const raw: string = fileIo.readTextSync(this.metaPath);
      const parsed: SceneMetaRaw = JSON.parse(raw) as SceneMetaRaw;
      if (typeof parsed.version === 'number' && parsed.version > 0) {
        return parsed.version;
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'readCachedVersion failed: %{public}s', JSON.stringify(error));
    }
    return 0;
  }

  private writeMeta(version: number): void {
    try {
      const meta: SceneMetaRaw = { version: version };
      const file: fileIo.File = fileIo.openSync(this.metaPath,
        fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, JSON.stringify(meta));
      } finally {
        fileIo.closeSync(file);
      }
    } catch (error) {
      hilog.warn(0x0000, TAG, 'writeMeta failed: %{public}s', JSON.stringify(error));
    }
  }

  async fetchManifest(): Promise<AssetManifestInfo | undefined> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await client.request(SERVER_BASE + '/assets/latest', {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 4000,
        readTimeout: 4000
      });
      if (resp.responseCode !== 200) {
        hilog.warn(0x0000, TAG, 'manifest http %{public}d', resp.responseCode);
        return undefined;
      }
      const parsed: AssetManifestRaw = JSON.parse(resp.result as string) as AssetManifestRaw;
      if (typeof parsed.version !== 'number' || typeof parsed.glb_url !== 'string' ||
        typeof parsed.geojson_url !== 'string' || typeof parsed.md5 !== 'string' ||
        typeof parsed.size_bytes !== 'number') {
        hilog.warn(0x0000, TAG, 'manifest fields invalid');
        return undefined;
      }
      return {
        version: parsed.version,
        glbUrl: parsed.glb_url,
        geojsonUrl: parsed.geojson_url,
        md5: parsed.md5,
        sizeBytes: parsed.size_bytes
      };
    } catch (error) {
      hilog.warn(0x0000, TAG, 'fetchManifest failed: %{public}s', JSON.stringify(error));
      return undefined;
    } finally {
      client.destroy();
    }
  }

  private async downloadTo(url: string, destPath: string): Promise<boolean> {
    const client: http.HttpRequest = http.createHttp();
    try {
      const resp: http.HttpResponse = await client.request(url, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 4000,
        readTimeout: 30000
      });
      if (resp.responseCode !== 200) {
        hilog.warn(0x0000, TAG, 'download http %{public}d', resp.responseCode);
        return false;
      }
      const buffer: ArrayBuffer = resp.result as ArrayBuffer;
      const file: fileIo.File = fileIo.openSync(destPath,
        fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      try {
        fileIo.writeSync(file.fd, buffer);
      } finally {
        fileIo.closeSync(file);
      }
      return true;
    } catch (error) {
      hilog.warn(0x0000, TAG, 'downloadTo failed: %{public}s', JSON.stringify(error));
      return false;
    } finally {
      client.destroy();
    }
  }

  private async md5OfFile(path: string): Promise<string> {
    const file: fileIo.File = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      const size: number = fileIo.statSync(file.fd).size;
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      fileIo.readSync(file.fd, buffer);
      const md: cryptoFramework.Md = cryptoFramework.createMd('MD5');
      await md.update({ data: new Uint8Array(buffer) });
      const digest: cryptoFramework.DataBlob = await md.digest();
      return AssetSyncService.toHexString(digest.data);
    } finally {
      fileIo.closeSync(file);
    }
  }

  private static toHexString(bytes: Uint8Array): string {
    let hex: string = '';
    for (let i = 0; i < bytes.length; i++) {
      const b: number = bytes[i];
      hex += HEX_CHARS[(b >> 4) & 0x0F];
      hex += HEX_CHARS[b & 0x0F];
    }
    return hex;
  }

  private cachedAsset(version: number, fromCloud: boolean): SceneAsset {
    const path: string = this.glbPathFor(version);
    if (version > 0 && this.hasLocalFile(path)) {
      return { sceneUri: path, version: version, fromCloud: fromCloud };
    }
    return { sceneUri: '', version: version, fromCloud: false };
  }

  /**
   * 返回可用的 3D 场景资产：云端最新 > 本地缓存 > 内置（sceneUri 为空串）。
   */
  async ensureLatestScene(context: common.Context): Promise<SceneAsset> {
    this.ensureDirs(context);
    const cachedVersion: number = this.readCachedVersion();
    const manifest: AssetManifestInfo | undefined = await this.fetchManifest();
    if (manifest === undefined) {
      return this.cachedAsset(cachedVersion, false);
    }
    if (manifest.version <= cachedVersion) {
      return this.cachedAsset(cachedVersion, false);
    }
    const destPath: string = this.glbPathFor(manifest.version);
    if (!await this.downloadTo(manifest.glbUrl, destPath)) {
      return this.cachedAsset(cachedVersion, false);
    }
    const md5: string = await this.md5OfFile(destPath);
    if (md5 !== manifest.md5) {
      hilog.warn(0x0000, TAG, 'md5 mismatch local=%{public}s expect=%{public}s',
        md5, manifest.md5);
      try {
        fileIo.unlinkSync(destPath);
      } catch (error) {
        hilog.warn(0x0000, TAG, 'unlink bad asset failed: %{public}s', JSON.stringify(error));
      }
      return this.cachedAsset(cachedVersion, false);
    }
    this.writeMeta(manifest.version);
    hilog.info(0x0000, TAG, 'scene v%{public}d synced (%{public}d bytes)',
      manifest.version, manifest.sizeBytes);
    return { sceneUri: destPath, version: manifest.version, fromCloud: true };
  }
}
