/**
 * MainPage — v2.0 五宫格悬浮底导
 *
 * 导航顺序：今日(0) | 记录(1) | 发布(2) | 统计(3) | 我的(4)
 * 中心 ⊕(索引2) 凸起圆球 + offset({y:-15}) → router.pushUrl(AddEntry)
 */

import DataManager from '../data/DataManager';
import { Shadow, R, S, F, L } from '../common/styles';
import { resolveColors } from '../common/ThemeManager';
import { MoodRecord, formatDateStr } from '../model/MoodRecord';
import { HomeTab } from './HomeTab';
import { TimelineTab } from './TimelineTab';
import { Profile } from './Profile';
import { StatsContent } from './Stats';
import { clearRefreshHandler, RefreshHandler, setRefreshHandler } from '../common/EditBridge';
import { syncSystemBars } from '../common/SystemBarManager';

const TAB_ICONS: Record<number, [Resource, Resource]> = {
  0: [$r('app.media.ic_today'), $r('app.media.ic_today_active')],
  1: [$r('app.media.ic_tab_record'), $r('app.media.ic_tab_record')],
  3: [$r('app.media.ic_stats'), $r('app.media.ic_stats_active')],
  4: [$r('app.media.ic_profile'), $r('app.media.ic_profile_active')],
};

@Entry
@Component
struct MainPage {
  @State tab: number = 0;
  @StorageLink('darkMode') @Watch('syncWindow') darkMode: boolean = false;
  @StorageLink('currentTheme') currentTheme: string = 'blossomPink';
  @State records: MoodRecord[] = [];
  @State today: string = formatDateStr(new Date());
  private shownRevision: number = -1;
  private dayTimer: number = -1;
  private refreshHandler: RefreshHandler = async (): Promise<void> => this.reload();

  pageTransition() {
    PageTransitionEnter({ duration: 220, curve: Curve.EaseOut })
      .opacity(0.6)
    PageTransitionExit({ duration: 220, curve: Curve.EaseIn })
      .opacity(0)
  }

  aboutToAppear(): void {
    setRefreshHandler(this.refreshHandler);
    this.reload().catch((err: Error) => {
      console.error('[MoodLite] initial records refresh failed: ' + JSON.stringify(err));
    });
    const rp = this.getUIContext().getRouter().getParams() as Record<string, Object>;
    if (rp && typeof rp['fromTab'] === 'number') {
      this.tab = rp['fromTab'];
    } else {
      const savedTab = AppStorage.get('moodlite_tab') as number;
      if (typeof savedTab === 'number') {
        this.tab = savedTab;
        AppStorage.delete('moodlite_tab');
      }
    }
    this.syncWindow();
  }

  syncWindow(): void {
    syncSystemBars(this.getUIContext().getHostContext(), this.darkMode);
  }

  onPageShow(): void {
    this.observeDay();
    if (DataManager.revision() !== this.shownRevision) {
      this.reload().catch((err: Error) => {
        console.error('[MoodLite] page-show records refresh failed: ' + JSON.stringify(err));
      });
    }
    this.syncWindow();
    const savedTab = AppStorage.get('moodlite_tab') as number;
    if (typeof savedTab === 'number') {
      this.tab = savedTab;
      AppStorage.delete('moodlite_tab');
    }
  }

  private observeDay(): void {
    if (this.dayTimer !== -1) clearTimeout(this.dayTimer);
    const now = new Date();
    const today = formatDateStr(now);
    if (this.today !== today) {
      this.today = today;
      DataManager.refreshWidgets();
    }
    const next = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
    this.dayTimer = setTimeout(() => { this.observeDay(); }, Math.max(500, next.getTime() - now.getTime() + 100));
  }

  onPageHide(): void {
    if (this.dayTimer !== -1) clearTimeout(this.dayTimer);
    this.dayTimer = -1;
  }

  aboutToDisappear(): void {
    this.onPageHide();
    clearRefreshHandler(this.refreshHandler);
  }

  async reload(): Promise<void> {
    if (!await DataManager.ensureInitialized()) return;
    const revision = DataManager.revision();
    if (this.shownRevision === revision) return;
    const rows = await DataManager.getAllRecords();
    if (revision < this.shownRevision) return;
    this.records = rows;
    this.shownRevision = revision;
    this.today = formatDateStr(new Date());
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%').height('100%')
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [[resolveColors(this.darkMode, this.currentTheme).PINK_LIGHT, 0.0],
                   [resolveColors(this.darkMode, this.currentTheme).BG, 1.0]],
        })
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      Column() {
        Tabs({ index: this.tab, barPosition: BarPosition.End }) {
          TabContent() {
            HomeTab({ records: this.records, today: this.today })
          }.tabBar('今日')

          TabContent() {
            TimelineTab({ records: this.records })
          }.tabBar('记录')

          TabContent() { Column() }.tabBar('+')

          TabContent() { this.Tab3() }.tabBar('统计')

          TabContent() { Profile() }.tabBar('我的')
        }
        .barHeight(0).barWidth('100%')
        .scrollable(false)
        .animationDuration(210)
        .onChange((i: number) => { this.tab = i; })
        }
        .width('100%').height('100%')

      Row() {
        this.Btn(0, '今日', TAB_ICONS[0][0], TAB_ICONS[0][1])
        this.Btn(1, '记录', TAB_ICONS[1][0], TAB_ICONS[1][1])
        this.CenterPlus()
        this.Btn(3, '统计', TAB_ICONS[3][0], TAB_ICONS[3][1])
        this.Btn(4, '我的', TAB_ICONS[4][0], TAB_ICONS[4][1])
      }
      .width('92%').constraintSize({ maxWidth: 560, minHeight: L.TAB_BAR_H })
      .backgroundColor(resolveColors(this.darkMode, this.currentTheme).CARD).borderRadius(R.CARD)
      .shadow(Shadow.CARD)
      .justifyContent(FlexAlign.SpaceEvenly).alignItems(VerticalAlign.Center)
      .margin({ bottom: S.MD })
    }
    .width('100%').height('100%')
  }

  @Builder Btn(i: number, lbl: string, normalIcon: Resource, activeIcon: Resource) {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width('94%').height(50)
        .backgroundColor(this.tab === i ? resolveColors(this.darkMode, this.currentTheme).PINK_LIGHT : 'transparent')
        .borderRadius(20)

      Column() {
        Image(this.tab === i ? activeIcon : normalIcon)
          .width(24).height(24).objectFit(ImageFit.Contain)
          .fillColor(this.tab === i
            ? resolveColors(this.darkMode, this.currentTheme).ACCENT_TEXT
            : resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY)
          .scale({ x: this.tab === i ? 1.08 : 1.0, y: this.tab === i ? 1.08 : 1.0 })
          .animation({ duration: 180, curve: Curve.EaseOut })
        Text(lbl).fontSize(F.SMALL)
          .fontColor(this.tab === i ? resolveColors(this.darkMode, this.currentTheme).ACCENT_TEXT : resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY).margin({ top: 2 })
      }
      .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
    }
    .layoutWeight(1).focusable(true).id('tab-' + i)
    .accessibilityText(lbl + (this.tab === i ? '，当前页' : ''))
    .onClick(() => { this.tab = i; })
  }

  @Builder CenterPlus() {
    Column() {
      Button() {
        Image($r('app.media.ic_plus')).width(28).height(28)
          .fillColor(resolveColors(this.darkMode, this.currentTheme).BTN_TEXT)
      }
      .width(50).height(50).borderRadius(R.FULL)
      .id('write-entry').accessibilityText('写一条带文字或标签的心情')
      .backgroundColor(resolveColors(this.darkMode, this.currentTheme).ACTION_BG)
      .shadow({ radius: 16, color: resolveColors(this.darkMode, this.currentTheme).PINK_LIGHT, offsetY: 6 })
      .onClick(() => {
        this.getUIContext().getRouter().pushUrl({ url: 'pages/AddEntry', params: { fromTab: this.tab } });
      })
    }
    .justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center).layoutWeight(1)
  }

  @Builder Tab3() {
    Column() {
      Column() {
        Row({ space: 6 }) {
          Text('情绪统计').fontSize(F.TITLE).fontWeight(FontWeight.Bold).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
          Image($r('app.media.ic_sparkles')).width(20).height(20).objectFit(ImageFit.Contain)
            .translate({ y: -4 })
        }
        Text('点日历，看看那天的心情').fontSize(14).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY).margin({ top: S.XS })
      }
      .width('100%').alignItems(HorizontalAlign.Start)
      .padding({ top: S.HEADER_TOP, bottom: S.XS, left: S.LG, right: S.LG })

      StatsContent({ records: this.records })
    }
    .width('100%').height('100%')
  }
}
