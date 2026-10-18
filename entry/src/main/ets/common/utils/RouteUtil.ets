import { router } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'RouteUtil';

export class RouteUtil {
  public static goSiteDetail(siteId: number): void {
    const params: Record<string, Object> = { 'siteId': siteId };
    router.pushUrl({ url: 'pages/SiteDetailPage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'goSiteDetail failed: %{public}s', JSON.stringify(error));
      });
  }

  public static goTwinScene(siteId: number): void {
    const params: Record<string, Object> = { 'siteId': siteId };
    router.pushUrl({ url: 'pages/TwinScenePage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'goTwinScene failed: %{public}s', JSON.stringify(error));
      });
  }

  public static goRoam(siteName: string): void {
    const params: Record<string, Object> = { 'siteName': siteName };
    router.pushUrl({ url: 'pages/RoamPage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'goRoam failed: %{public}s', JSON.stringify(error));
      });
  }

  public static goMapPreview(name: string, lng: number, lat: number, subtitle: string): void {
    const params: Record<string, Object> = {
      'name': name,
      'lng': lng,
      'lat': lat,
      'subtitle': subtitle
    };
    router.pushUrl({ url: 'pages/MapPreviewPage', params: params })
      .catch((error: BusinessError) => {
        hilog.error(0x0000, TAG, 'goMapPreview failed: %{public}s', JSON.stringify(error));
      });
  }

  public static parseSiteId(params: Object | undefined): number {
    if (params === undefined || params === null) {
      return -1;
    }
    const record: Record<string, Object> = params as Record<string, Object>;
    const raw: Object | undefined = record['siteId'];
    if (typeof raw === 'string') {
      const n: number = Number(raw);
      return Number.isNaN(n) ? -1 : n;
    }
    if (typeof raw === 'number') {
      return raw;
    }
    return -1;
  }
}
