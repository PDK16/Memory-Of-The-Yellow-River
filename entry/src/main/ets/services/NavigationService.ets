import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'NavigationService';

export type NavResult = 'opened' | 'failed';

/**
 * 遗址导航服务（预留百度地图接入点）：
 * 当前通过 Deep Linking（baidumap:// 协议 + openLink）唤起已安装的
 * 百度地图 App 直达驾车导航页；未安装或唤起失败由调用方兜底提示。
 * 后续接入百度地图 SDK 后，可在此服务内替换为应用内导航实现，
 * 页面调用方无需改动。
 */
export class NavigationService {
  static buildBaiduNavUri(lng: number, lat: number): string {
    return `baidumap://map/direction?destination=${lat.toFixed(6)},${lng.toFixed(6)}` +
      `&coord_type=gcj02&mode=driving&src=huanghe.memory`;
  }

  static async startNavigation(context: common.UIAbilityContext,
    name: string, lng: number, lat: number): Promise<NavResult> {
    const link: string = NavigationService.buildBaiduNavUri(lng, lat);
    try {
      await context.openLink(link, { appLinkingOnly: false });
      return 'opened';
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'openLink failed (site %{public}s): %{public}d %{public}s',
        name, err.code, err.message ?? '');
      return 'failed';
    }
  }
}
