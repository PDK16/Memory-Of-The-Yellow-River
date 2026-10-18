import { bundleManager, common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TAG = 'NavigationService';

export type MapApp = 'amap' | 'baidu' | 'tencent';

/**
 * 遗址导航服务：
 * 通过 Deep Link 唤起手机已安装的三方地图 App（高德/百度/腾讯）直达驾车导航。
 * 安装检测基于 bundleManager.canOpenLink，需在 module.json5 的 querySchemes
 * 中声明对应 scheme（amapuri/baidumap/qqmap）；未安装时由调用方提示。
 */
export class NavigationService {
  /** 构建三方地图 Deep Link 导航 URI（站点坐标系为 GCJ-02） */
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

  /** 检测对应地图 App 是否已安装（scheme 未在 querySchemes 声明时按未安装处理） */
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

  /**
   * 打开指定地图 App 开始导航：
   * 返回 true 表示已成功唤起；false 表示该地图未安装。
   */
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
