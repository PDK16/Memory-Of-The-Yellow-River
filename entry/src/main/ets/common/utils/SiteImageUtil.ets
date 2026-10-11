import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG: string = 'SiteImageUtil';
const IMAGE_DIR: string = 'site_images/';
const FILE_PATTERN: RegExp = /^(\d+)_(\d+)\.(jpg|jpeg|png|webp)$/;

interface LocalImageEntry {
  path: string;
  seq: number;
}

/**
 * 内置 rawfile 遗址图片缓存：
 * site_images/ 下图片按 {siteId}_{序号}.jpg 命名，
 * 首次调用后缓存每个遗址的第一张图，用于 OSS 图片未同步时的本地回退。
 */
export class SiteImageUtil {
  private static cache: Map<number, LocalImageEntry> = new Map<number, LocalImageEntry>();
  private static loading: boolean = false;

  static ensureLoaded(context: common.Context): void {
    if (SiteImageUtil.cache.size > 0 || SiteImageUtil.loading) {
      return;
    }
    SiteImageUtil.loading = true;
    try {
      context.resourceManager.getRawFileList(IMAGE_DIR, (error: BusinessError, value: Array<string>) => {
        SiteImageUtil.loading = false;
        if (error !== null && error !== undefined) {
          hilog.error(0x0000, TAG, 'getRawFileList failed: %{public}s', JSON.stringify(error));
          return;
        }
        for (let i = 0; i < value.length; i++) {
          const entry: string = value[i];
          const slash: number = entry.lastIndexOf('/');
          const name: string = slash >= 0 ? entry.substring(slash + 1) : entry;
          const match: RegExpMatchArray | null = name.match(FILE_PATTERN);
          if (match === null) {
            continue;
          }
          const id: number = Number.parseInt(match[1], 10);
          const seq: number = Number.parseInt(match[2], 10);
          const path: string = IMAGE_DIR + name;
          const prev: LocalImageEntry | undefined = SiteImageUtil.cache.get(id);
          if (prev === undefined || seq < prev.seq) {
            const item: LocalImageEntry = { path: path, seq: seq };
            SiteImageUtil.cache.set(id, item);
          }
        }
        hilog.info(0x0000, TAG, 'local site images cached: %{public}d sites', SiteImageUtil.cache.size);
      });
    } catch (error) {
      SiteImageUtil.loading = false;
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'ensureLoaded failed: %{public}s', JSON.stringify(err));
    }
  }

  static localPath(siteId: number): string {
    const entry: LocalImageEntry | undefined = SiteImageUtil.cache.get(siteId);
    return entry === undefined ? '' : entry.path;
  }

  static hasLocal(siteId: number): boolean {
    return SiteImageUtil.localPath(siteId) !== '';
  }
}
