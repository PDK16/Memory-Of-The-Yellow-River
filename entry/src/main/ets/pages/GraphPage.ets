import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DbHelper } from '../repository/DbHelper';
import { SiteRepository, SiteFilters } from '../repository/SiteRepository';
import { ThemeRepository } from '../repository/ThemeRepository';
import { CloudSyncService } from '../services/CloudSyncService';
import { Site } from '../model/Site';
import { ThemeNode, ThemeEdge } from '../model/Theme';
import { KnowledgeGraphCanvas } from '../components/KnowledgeGraphCanvas';
import { RouteUtil } from '../common/utils/RouteUtil';
import {
  COLOR_PRIMARY,
  COLOR_SELECTED,
  COLOR_TEXT_PRIMARY,
  COLOR_TEXT_SECONDARY,
  COLOR_TEXT_TERTIARY,
  COLOR_UNSELECTED
} from '../common/constants/Constants';

const TAG = 'GraphPage';

@CustomDialog
struct RenameThemeDialog {
  controller?: CustomDialogController;
  @Link nameText: string;
  confirm: (name: string) => void = (name: string) => {};

  build() {
    Column({ space: 16 }) {
      Text('重命名主题')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor('#111827')
      TextInput({ text: this.nameText, placeholder: '输入新的主题名称' })
        .height(42)
        .fontSize(14)
        .backgroundColor('#F3F4F6')
        .borderRadius(8)
        .onChange((value: string) => {
          this.nameText = value;
        })
      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .fontSize(14)
          .backgroundColor(COLOR_UNSELECTED)
          .fontColor('#374151')
          .onClick(() => {
            this.controller?.close();
          })
        Button('确定')
          .layoutWeight(1)
          .fontSize(14)
          .backgroundColor('#8B5CF6')
          .fontColor(Color.White)
          .onClick(() => {
            this.confirm(this.nameText);
            this.controller?.close();
          })
      }
      .width('100%')
    }
    .padding(20)
    .width('92%')
  }
}

@Component
export struct GraphPage {
  @State themes: ThemeNode[] = [];
  @State edges: ThemeEdge[] = [];
  @State sites: Site[] = [];
  @State newThemeName: string = '';
  @State selectedThemeId: number = 0;
  @State loading: boolean = true;
  @State renameText: string = '';
  private renamingThemeId: number = 0;
  private renameDialogController: CustomDialogController = new CustomDialogController({
    builder: RenameThemeDialog({
      nameText: this.renameText,
      confirm: (name: string): void => {
        this.applyRename(name);
      }
    }),
    autoCancel: true,
    alignment: DialogAlignment.Center
  });

  aboutToAppear(): void {
    this.refreshAll();
  }

  async refreshAll(): Promise<void> {
    await CloudSyncService.syncThemes(getContext(this));
    await this.refreshSites();
    await this.refreshGraph();
    this.loading = false;
  }

  async refreshSites(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: SiteRepository = new SiteRepository(store);
      const filters: SiteFilters = {};
      this.sites = await repo.querySites(filters);
    } catch (error) {
      hilog.error(0x0000, TAG, 'refreshSites failed: %{public}s', JSON.stringify(error));
    }
  }

  async refreshGraph(): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: ThemeRepository = new ThemeRepository(store);
      const graph = await repo.getThemeGraph();
      this.themes = graph.themes;
      this.edges = graph.edges;
      if (this.selectedThemeId !== 0) {
        let stillExists = false;
        for (let i = 0; i < this.themes.length; i++) {
          if (this.themes[i].id === this.selectedThemeId) {
            stillExists = true;
          }
        }
        if (!stillExists) {
          this.selectedThemeId = 0;
        }
      }
    } catch (error) {
      hilog.error(0x0000, TAG, 'refreshGraph failed: %{public}s', JSON.stringify(error));
    }
  }

  async addNewTheme(): Promise<void> {
    const name: string = this.newThemeName.trim();
    if (name === '') {
      this.showToast('请输入主题名称');
      return;
    }
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: ThemeRepository = new ThemeRepository(store);
      const theme = await repo.addTheme(name, '');
      this.newThemeName = '';
      this.selectedThemeId = theme.id;
      await this.refreshGraph();
      CloudSyncService.pushThemes(getContext(this));
      this.showToast('创建成功');
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'addNewTheme failed: %{public}s', JSON.stringify(err));
      this.showToast('创建失败，请重试');
    }
  }

  private showToast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message, duration: 1500 });
  }

  private openRename(theme: ThemeNode): void {
    this.renamingThemeId = theme.id;
    this.renameText = theme.name;
    this.renameDialogController.open();
  }

  async applyRename(name: string): Promise<void> {
    const newName: string = name.trim();
    if (newName === '') {
      this.showToast('主题名称不能为空');
      return;
    }
    if (this.renamingThemeId === 0) {
      return;
    }
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: ThemeRepository = new ThemeRepository(store);
      await repo.renameTheme(this.renamingThemeId, newName);
      this.renamingThemeId = 0;
      await this.refreshGraph();
      CloudSyncService.pushThemes(getContext(this));
      this.showToast('重命名成功');
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'applyRename failed: %{public}s', JSON.stringify(err));
      this.showToast('重命名失败，请重试');
    }
  }

  async deleteTheme(themeId: number): Promise<void> {
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: ThemeRepository = new ThemeRepository(store);
      await repo.deleteTheme(themeId);
      if (this.selectedThemeId === themeId) {
        this.selectedThemeId = 0;
      }
      await this.refreshGraph();
      CloudSyncService.pushThemes(getContext(this));
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'deleteTheme failed: %{public}s', JSON.stringify(err));
    }
  }

  async toggleSite(siteId: number): Promise<void> {
    if (this.selectedThemeId === 0) {
      return;
    }
    try {
      const store = await DbHelper.getRdbStore(getContext(this));
      const repo: ThemeRepository = new ThemeRepository(store);
      let bound = false;
      for (let i = 0; i < this.edges.length; i++) {
        if (this.edges[i].themeId === this.selectedThemeId && this.edges[i].siteId === siteId) {
          bound = true;
        }
      }
      if (bound) {
        await repo.unbindSiteFromTheme(this.selectedThemeId, siteId);
      } else {
        await repo.bindSiteToTheme(this.selectedThemeId, siteId);
      }
      await this.refreshGraph();
      CloudSyncService.pushThemes(getContext(this));
    } catch (error) {
      const err = error as BusinessError;
      hilog.error(0x0000, TAG, 'toggleSite failed: %{public}s', JSON.stringify(err));
    }
  }

  private siteName(siteId: number): string {
    for (let i = 0; i < this.sites.length; i++) {
      if (this.sites[i].id === siteId) {
        return this.sites[i].name;
      }
    }
    return '遗址' + siteId.toString();
  }

  private boundSiteIds(themeId: number): number[] {
    const ids: number[] = [];
    for (let i = 0; i < this.edges.length; i++) {
      if (this.edges[i].themeId === themeId) {
        ids.push(this.edges[i].siteId);
      }
    }
    return ids;
  }

  build() {
    Scroll() {
      Column({ space: 12 }) {
        Text('黄河知识图谱')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(COLOR_TEXT_PRIMARY)
          .width('100%')

        Row({ space: 10 }) {
          TextInput({ placeholder: '新建主题，如「彩陶之路」', text: $$this.newThemeName })
            .layoutWeight(1)
            .height(38)
            .fontSize(13)
            .backgroundColor(COLOR_UNSELECTED)
            .borderRadius(8)
          Text('创建')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_PRIMARY)
            .onClick(() => {
              this.addNewTheme();
            })
        }
        .width('100%')

        KnowledgeGraphCanvas({
          themes: this.themes,
          edges: this.edges,
          sites: this.sites
        })
          .width('100%')
          .borderRadius(12)
          .backgroundColor('#FFFFFF')

        if (this.themes.length === 0) {
          Text(this.loading ? '加载中…' : '暂无主题，先创建一个吧')
            .fontSize(13)
            .fontColor(COLOR_TEXT_TERTIARY)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding(16)
        } else {
          ForEach(this.themes, (theme: ThemeNode) => {
            Column({ space: 8 }) {
              Row({ space: 10 }) {
                Text(theme.name)
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.selectedThemeId === theme.id ? COLOR_PRIMARY : COLOR_TEXT_PRIMARY)
                  .layoutWeight(1)
                Text(`${theme.count} 处遗址`)
                  .fontSize(12)
                  .fontColor(COLOR_TEXT_SECONDARY)
                Text('重命名')
                  .fontSize(12)
                  .fontColor(COLOR_PRIMARY)
                  .padding({ left: 8 })
                  .onClick(() => {
                    this.openRename(theme);
                  })
                Text('编辑')
                  .fontSize(12)
                  .fontColor(COLOR_PRIMARY)
                  .padding({ left: 8 })
                  .onClick(() => {
                    this.selectedThemeId = theme.id;
                  })
                Text('删除')
                  .fontSize(12)
                  .fontColor('#DC2626')
                  .padding({ left: 8 })
                  .onClick(() => {
                    this.deleteTheme(theme.id);
                  })
              }
              .width('100%')

              if (this.boundSiteIds(theme.id).length === 0) {
                Text('尚未绑定遗址')
                  .fontSize(12)
                  .fontColor(COLOR_TEXT_TERTIARY)
              } else {
                Flex({ wrap: FlexWrap.Wrap }) {
                  ForEach(this.boundSiteIds(theme.id).slice(0, 10), (siteId: number) => {
                    Text(this.siteName(siteId))
                      .fontSize(12)
                      .fontColor(COLOR_TEXT_SECONDARY)
                      .backgroundColor(COLOR_UNSELECTED)
                      .borderRadius(12)
                      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                      .margin({ right: 6, bottom: 6 })
                      .onClick(() => {
                        RouteUtil.goSiteDetail(siteId);
                      })
                  }, (siteId: number) => theme.id.toString() + '_' + siteId.toString())
                }
                .width('100%')
              }

              if (this.selectedThemeId === theme.id) {
                Divider().color('#E5E7EB')
                Row({ space: 8 }) {
                  Text('点选下方遗址，加入该主题（再点一次移除）')
                    .fontSize(11)
                    .fontColor(COLOR_TEXT_TERTIARY)
                    .layoutWeight(1)
                  Text('完成')
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(Color.White)
                    .backgroundColor(COLOR_PRIMARY)
                    .borderRadius(10)
                    .padding({ left: 12, right: 12, top: 4, bottom: 4 })
                    .onClick(() => {
                      this.selectedThemeId = 0;
                    })
                }
                .width('100%')
              }
            }
            .alignItems(HorizontalAlign.Start)
            .padding(14)
            .borderRadius(12)
            .backgroundColor(this.selectedThemeId === theme.id ? COLOR_SELECTED : '#F9FAFB')
            .width('100%')
          }, (theme: ThemeNode) => theme.id.toString() + '_' + theme.name +
            '_' + theme.count.toString())
        }

        if (this.selectedThemeId !== 0) {
          Text('全部遗址')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(COLOR_TEXT_PRIMARY)
            .width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.sites, (site: Site) => {
              Text(site.name)
                .fontSize(12)
                .fontColor(this.boundSiteIds(this.selectedThemeId).includes(site.id)
                  ? COLOR_PRIMARY : COLOR_TEXT_SECONDARY)
                .backgroundColor(this.boundSiteIds(this.selectedThemeId).includes(site.id)
                  ? COLOR_SELECTED : COLOR_UNSELECTED)
                .borderRadius(12)
                .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                .margin({ right: 6, bottom: 6 })
                .onClick(() => {
                  this.toggleSite(site.id);
                })
            }, (site: Site) => 'all_' + site.id.toString() + '_' +
              this.boundSiteIds(this.selectedThemeId).includes(site.id).toString())
          }
          .width('100%')
        }
      }
      .padding(16)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
    .scrollBar(BarState.Off)
  }
}
