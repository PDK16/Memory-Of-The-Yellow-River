import { router } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { NavigationService, MapApp } from '../services/NavigationService';
import { COLOR_TEXT_SECONDARY } from '../common/constants/Constants';

const TAG = 'MapPreviewPage';

function parseStrParam(params: Object | undefined, key: string, fallback: string): string {
  if (params === undefined || params === null) {
    return fallback;
  }
  const record: Record<string, Object> = params as Record<string, Object>;
  const raw: Object | undefined = record[key];
  return typeof raw === 'string' ? raw : fallback;
}

function parseNumParam(params: Object | undefined, key: string, fallback: number): number {
  if (params === undefined || params === null) {
    return fallback;
  }
  const record: Record<string, Object> = params as Record<string, Object>;
  const raw: Object | undefined = record[key];
  if (typeof raw === 'number') {
    return raw;
  }
  if (typeof raw === 'string') {
    const n: number = Number(raw);
    if (!Number.isNaN(n)) {
      return n;
    }
  }
  return fallback;
}

/**
 * 遗址 2D 地图预览页（仿微信位置消息详情）：
 * 全屏 Leaflet + 高德栅格瓦片展示遗址坐标与红色大头针；
 * 底部白色圆角卡片展示遗址名称/朝代/城市，绿色"去导航"按钮
 * 弹出打开方式（高德/百度/腾讯），检测未安装时提示"该地图未安装"。
 */
@Entry
@Component
struct MapPreviewPage {
  @State siteName: string = '遗址位置';
  @State siteSubtitle: string = '';
  private siteLng: number = 113.65;
  private siteLat: number = 34.75;
  private webController: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    const params: Object | undefined = router.getParams();
    this.siteName = parseStrParam(params, 'name', '遗址位置');
    this.siteSubtitle = parseStrParam(params, 'subtitle', '');
    this.siteLng = parseNumParam(params, 'lng', 113.65);
    this.siteLat = parseNumParam(params, 'lat', 34.75);
  }

  private flyToSite(): void {
    const js: string =
      `setLocation(${this.siteLat}, ${this.siteLng}, ${JSON.stringify(this.siteName)})`;
    this.webController.runJavaScript(js)
      .catch((error: BusinessError) => {
        hilog.warn(0x0000, TAG, 'runJavaScript failed: %{public}s', JSON.stringify(error));
      });
  }

  private showMapPicker(): void {
    this.getUIContext().showActionSheet({
      title: '选择打开方式',
      message: '请选择用于导航的地图应用',
      sheets: [
        {
          icon: $r('app.media.icon_map_amap'),
          title: '高德地图',
          action: (): void => {
            this.openMap('amap', '高德地图');
          }
        },
        {
          icon: $r('app.media.icon_map_baidu'),
          title: '百度地图',
          action: (): void => {
            this.openMap('baidu', '百度地图');
          }
        },
        {
          icon: $r('app.media.icon_map_tencent'),
          title: '腾讯地图',
          action: (): void => {
            this.openMap('tencent', '腾讯地图');
          }
        }
      ]
    });
  }

  private async openMap(app: MapApp, label: string): Promise<void> {
    const context: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    const ok: boolean =
      await NavigationService.openMapApp(context, app, this.siteName, this.siteLng, this.siteLat);
    if (!ok) {
      this.getUIContext().getPromptAction().showToast({
        message: '该地图未安装',
        duration: 2000
      });
      return;
    }
    this.getUIContext().getPromptAction().showToast({
      message: `正在打开${label}，导航到${this.siteName}…`,
      duration: 2000
    });
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 全屏 2D 地图
      Web({ src: $rawfile('map/map_preview.html'), controller: this.webController })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .onPageEnd(() => {
          this.flyToSite();
        })

      // 底部位置卡片（仿微信位置详情）
      Column() {
        Text(this.siteName)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F2329')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.siteSubtitle)
          .fontSize(13)
          .fontColor(COLOR_TEXT_SECONDARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 6 })
        Button('去导航')
          .width('100%')
          .height(48)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#07C160')
          .borderRadius(24)
          .margin({ top: 18 })
          .onClick(() => {
            this.showMapPicker();
          })
      }
      .alignItems(HorizontalAlign.Start)
      .width('100%')
      .padding({ left: 20, right: 20, top: 18, bottom: 30 })
      .backgroundColor('#FFFFFF')
      .borderRadius({ topLeft: 16, topRight: 16 })

      // 左上角悬浮返回按钮
      Row() {
        Text('‹')
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor('#333333')
          .margin({ top: -6 })
      }
      .width(40)
      .height(40)
      .justifyContent(FlexAlign.Center)
      .backgroundColor('rgba(255,255,255,0.92)')
      .borderRadius(20)
      .shadow({ radius: 8, color: 'rgba(0,0,0,0.18)', offsetY: 2 })
      .position({ x: 16, y: 56 })
      .onClick(() => {
        router.back();
      })
    }
    .width('100%')
    .height('100%')
  }
}
