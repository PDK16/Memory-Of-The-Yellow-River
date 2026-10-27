import { bundleManager, common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'NavigationService';

export type MapApp = 'amap' | 'baidu' | 'tencent';

export class NavigationService {
  static buildNavUri(app: MapApp, name: string, lng: number, lat: number): string {
    if (app === 'amap') {
      return 'amapuri://route/plan/?sourceApplication=huanghe.memory' +
        `&dname=${encodeURIComponent(name)}&dlon=${lng.toFixed(6)}&dlat=${lat.toFixed(6)}` +
        '&dev=0&mt=0&t=0';
    }
    if (app === 'tencent') {
      return 'qqmap://map/routeplan?type=drive' +
        `&to=${encodeURIComponent(name)}&tocoord=${lat.toFixed(6)},${lng.toFixed(6)}` +
        '&policy=1&referer=huanghe.memory';
    }
    return 'baidumap://map/direction' +
      `?destination=${encodeURIComponent(name)}|${lat.toFixed(6)},${lng.toFixed(6)}` +
      '&coord_type=gcj02&mode=driving&src=huanghe.memory';
  }

  static async isMapInstalled(app: MapApp, name: string, lng: number, lat: number): Promise<boolean> {
    const uri: string = NavigationService.buildNavUri(app, name, lng, lat);
    try {
      return await bundleManager.canOpenLink(uri);
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'canOpenLink failed: %{public}d %{public}s', err.code, err.message ?? '');
      return false;
    }
  }

  static async openMapApp(context: common.UIAbilityContext, app: MapApp,
    name: string, lng: number, lat: number): Promise<boolean> {
    const installed: boolean = await NavigationService.isMapInstalled(app, name, lng, lat);
    if (!installed) {
      return false;
    }
    const uri: string = NavigationService.buildNavUri(app, name, lng, lat);
    try {
      await context.openLink(uri, { appLinkingOnly: false });
      return true;
    } catch (error) {
      const err = error as BusinessError;
      hilog.warn(0x0000, TAG, 'openLink failed: %{public}d %{public}s', err.code, err.message ?? '');
      return false;
    }
  }
}
