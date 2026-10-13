import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { relationalStore } from '@kit.ArkData';
import { SERVER_BASE } from '../common/constants/Constants';
import { DbHelper } from '../repository/DbHelper';
import { SiteRepository } from '../repository/SiteRepository';

const TAG: string = 'OssAssetService';
const RAW_DIR: string = 'site_images/';
const OBJECT_PREFIX: string = 'app/site_images/';
const FILE_RE: RegExp = /^(\d+)_(\d+)\.(jpg|png)$/;

export interface OssUploadProgress {
  total: number;
  done: number;
  uploaded: number;
  skipped: number;
  failed: number;
}

export interface OssUploadSummary {
  uploaded: number;
  skipped: number;
  failed: number;
}

interface UploadSignRaw {
  put_url?: string;
  public_url?: string;
}

interface UploadSign {
  putUrl: string;
  publicUrl: string;
}

function listRawFiles(context: common.Context, dir: string): Promise<string[]> {
  return new Promise<string[]>((resolve) => {
    context.resourceManager.getRawFileList(dir, (error: BusinessError, files: string[]) => {
      if (error) {
        hilog.warn(0x0000, TAG, 'listRawFiles failed: %{public}s', JSON.stringify(error));
        resolve([]);
        return;
      }
      resolve(files);
    });
  });
}

function extractSign(raw: object): UploadSign | undefined {
  const parsed: UploadSignRaw = raw as UploadSignRaw;
  if (typeof parsed.put_url !== 'string' || typeof parsed.public_url !== 'string') {
    return undefined;
  }
  const sign: UploadSign = { putUrl: parsed.put_url, publicUrl: parsed.public_url };
  return sign;
}

/**
 * OSS 资源上云服务：
 * 服务器（/assets/upload-sign，JWT 鉴权）签发预签名 PUT URL，
 * App 端用 ArkTS http 直传 OSS，不持有 AK/SK；
 * 上传后把公网 https 链接写回本地 RDB sites.images（逗号分隔）。
 */
export class OssAssetService {
  private makeClient(): http.HttpRequest {
    return http.createHttp();
  }

  private async fetchUploadSign(token: string, objectKey: string,
    contentType: string): Promise<UploadSign> {
    const client: http.HttpRequest = this.makeClient();
    try {
      const body: string = JSON.stringify({
        'object_key': objectKey,
        'content_type': contentType
      } as Record<string, string>);
      const resp: http.HttpResponse = await client.request(`${SERVER_BASE}/assets/upload-sign`, {
        method: http.RequestMethod.POST,
        header: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${token}`
        },
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 8000,
        readTimeout: 8000
      });
      if (resp.responseCode !== 200) {
        throw new Error(`upload-sign failed: ${resp.responseCode}`);
      }
      const sign: UploadSign | undefined = extractSign(JSON.parse(resp.result as string) as object);
      if (sign === undefined) {
        throw new Error('upload-sign malformed response');
      }
      return sign;
    } finally {
      client.destroy();
    }
  }

  private toExactBuffer(data: Uint8Array): ArrayBuffer {
    const buffer: ArrayBuffer = new ArrayBuffer(data.length);
    const view: Uint8Array = new Uint8Array(buffer);
    view.set(data);
    return buffer;
  }

  private async putToOss(putUrl: string, data: Uint8Array, contentType: string): Promise<void> {
    const body: ArrayBuffer = this.toExactBuffer(data);
    const client: http.HttpRequest = this.makeClient();
    try {
      const resp: http.HttpResponse = await client.request(putUrl, {
        method: http.RequestMethod.PUT,
        header: { 'Content-Type': contentType },
        extraData: body,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 10000,
        readTimeout: 30000
      });
      if (resp.responseCode !== 200) {
        throw new Error(`oss put failed: ${resp.responseCode}`);
      }
    } finally {
      client.destroy();
    }
  }

  /** 上传单个 rawfile 图片到 OSS，返回公网 https 链接。 */
  async uploadRawImage(context: common.Context, token: string, rawPath: string,
    objectKey: string): Promise<string> {
    const contentType: string = objectKey.endsWith('.png') ? 'image/png' : 'image/jpeg';
    const sign: UploadSign = await this.fetchUploadSign(token, objectKey, contentType);
    const data: Uint8Array = context.resourceManager.getRawFileContentSync(rawPath);
    await this.putToOss(sign.putUrl, data, contentType);
    return sign.publicUrl;
  }

  /** 上传任意字节到 OSS（如相册头像），返回公网 https 链接。 */
  async uploadBytes(token: string, data: Uint8Array, objectKey: string): Promise<string> {
    const contentType: string = objectKey.endsWith('.png') ? 'image/png' : 'image/jpeg';
    const sign: UploadSign = await this.fetchUploadSign(token, objectKey, contentType);
    await this.putToOss(sign.putUrl, data, contentType);
    return sign.publicUrl;
  }

  /**
   * 批量把 rawfile site_images/ 下 {siteId}_n.jpg 上传到 OSS，
   * 并把 https 链接按文件顺序写回 sites.images；已上传过的（幂等）自动跳过。
   */
  async upgradeSiteImages(context: common.Context, token: string,
    onProgress?: (progress: OssUploadProgress) => void): Promise<OssUploadSummary> {
    const summary: OssUploadSummary = { uploaded: 0, skipped: 0, failed: 0 };
    const store: relationalStore.RdbStore = await DbHelper.getRdbStore(context);
    const siteRepo: SiteRepository = new SiteRepository(store);
    const files: string[] = await listRawFiles(context, RAW_DIR);
    const matched: string[] = files.filter((f: string) => FILE_RE.test(f)).sort();
    const progress: OssUploadProgress = {
      total: matched.length, done: 0,
      uploaded: 0, skipped: 0, failed: 0
    };
    // 按站点 id 分组
    const groupBySite: Map<number, string[]> = new Map<number, string[]>();
    for (const file of matched) {
      const siteId: number = parseInt(file.split('_')[0]);
      const bucket: string[] | undefined = groupBySite.get(siteId);
      if (bucket === undefined) {
        groupBySite.set(siteId, [file]);
      } else {
        bucket.push(file);
      }
    }
    const siteIds: number[] = Array.from(groupBySite.keys()).sort((a: number, b: number) => a - b);
    for (const siteId of siteIds) {
      const siteFiles: string[] = groupBySite.get(siteId) ?? [];
      const site = await siteRepo.getSiteById(siteId);
      if (site === undefined) {
        progress.done += siteFiles.length;
        progress.skipped += siteFiles.length;
        summary.skipped += siteFiles.length;
        this.reportProgress(onProgress, progress);
        continue;
      }
      const existing: string[] = site.images;
      const finalUrls: string[] = [];
      let siteDirty: boolean = false;
      for (const file of siteFiles) {
        const objectKey: string = `${OBJECT_PREFIX}${file}`;
        let url: string = '';
        for (const candidate of existing) {
          if (candidate.endsWith(`/${objectKey}`)) {
            url = candidate;
            break;
          }
        }
        if (url === '') {
          try {
            url = await this.uploadRawImage(context, token, `${RAW_DIR}${file}`, objectKey);
            summary.uploaded++;
            progress.uploaded++;
            siteDirty = true;
          } catch (error) {
            const err = error as BusinessError;
            hilog.error(0x0000, TAG, 'upload %{public}s failed: %{public}s',
              objectKey, JSON.stringify(err));
            summary.failed++;
            progress.failed++;
          }
        } else {
          summary.skipped++;
          progress.skipped++;
        }
        if (url !== '') {
          finalUrls.push(url);
        }
        progress.done++;
        this.reportProgress(onProgress, progress);
      }
      if (siteDirty && finalUrls.length > 0) {
        await siteRepo.updateImages(siteId, finalUrls);
      }
    }
    return summary;
  }

  private reportProgress(cb: ((progress: OssUploadProgress) => void) | undefined,
    progress: OssUploadProgress): void {
    if (cb !== undefined) {
      cb(progress);
    }
  }
}
