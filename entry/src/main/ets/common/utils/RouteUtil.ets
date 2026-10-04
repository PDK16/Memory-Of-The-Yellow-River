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
}
