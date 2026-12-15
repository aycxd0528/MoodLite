import { ControlLens } from '../common/components/ControlLens';
import DataManager from '../data/DataManager';
import { S, F, L } from '../common/styles';
import { resolveColors, symbolFilter } from '../common/ThemeManager';
import { formatDateStr } from '../model/MoodRecord';
import { HomeTab } from './HomeTab';
import { TimelineTab } from './TimelineTab';
import { Profile } from './Profile';
import { StatsContent } from './Stats';
import { clearRefreshHandler, RefreshHandler, setRefreshHandler } from '../common/EditBridge';
import { syncSystemBars } from '../common/SystemBarManager';

// Keep legacy route keys (0, 1, 3, 4) without a fifth, empty tab.
const ROUTES: number[] = [0, 1, 3, 4];

@Entry
@Component
struct MainPage {
  @State tab: number = 0;
  @StorageLink('darkMode') @Watch('syncWindow') darkMode: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;
  @State revision: number = -1;
  @State opening: boolean = false;
  @State today: string = formatDateStr(new Date());
  private dayTimer: number = -1;
  private refreshHandler: RefreshHandler = async (): Promise<void> => this.reload();

  pageTransition() {
    PageTransitionEnter({ duration: this.reduceMotion ? 0 : 220, curve: Curve.EaseOut })
      .opacity(0.6)
    PageTransitionExit({ duration: this.reduceMotion ? 0 : 220, curve: Curve.EaseIn })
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
    if (DataManager.revision() !== this.revision) {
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
    this.revision = DataManager.revision();
    this.today = formatDateStr(new Date());
  }

  private async openEditor(): Promise<void> {
    if (this.opening) return;
    this.opening = true;
    try {
      await this.getUIContext().getRouter().pushUrl({ url: 'pages/AddEntry', params: { fromTab: this.tab } });
    } catch (_err) {
      this.getUIContext().getPromptAction().showToast({ message: '暂时无法打开记录页' });
    } finally {
      this.opening = false;
    }
  }

  @Builder
  destination(key: number, title: string, icon: Resource) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 4 }) {
        Image(icon).width(23).height(23).objectFit(ImageFit.Contain)
          .colorFilter(symbolFilter(this.darkMode))
        Text(title).fontSize(12).fontWeight(this.tab === key ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.tab === key ? resolveColors(this.darkMode).ACCENT_TEXT : resolveColors(this.darkMode).TEXT_GRAY)
      }.width('100%').padding({ top: 7, bottom: 7 })
    }.layoutWeight(1).padding(0).borderRadius(20).constraintSize({ minHeight: 52, minWidth: 44 })
    .backgroundColor(this.tab === key ? resolveColors(this.darkMode).SELECTED_BG : Color.Transparent)
    .id('tab-' + key).accessibilityText(title + (this.tab === key ? '，当前页' : ''))
    .onClick(() => { this.tab = key; })
  }

  build() {
    Column() {
      Tabs({ index: Math.max(0, ROUTES.indexOf(this.tab)), barPosition: BarPosition.End }) {
        TabContent() {
          HomeTab({ revision: this.revision, today: this.today })
        }.tabBar('今日')
        TabContent() {
          TimelineTab({ revision: this.revision })
        }.tabBar('记录')
        TabContent() {
          Column() {
            Text('回顾').fontSize(F.TITLE).fontWeight(FontWeight.Bold)
              .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
              .width('100%').padding({ left: S.LG, top: S.HEADER_TOP, bottom: S.SM })
            StatsContent({ revision: this.revision })
          }.width('100%').height('100%')
        }.tabBar('回顾')
        TabContent() { Profile() }.tabBar('设置')
      }
      .layoutWeight(1).width('100%').barHeight(0).scrollable(false).animationDuration(this.reduceMotion ? 0 : 200)
      .onChange((index: number) => {
        if (index >= 0 && index < ROUTES.length) this.tab = ROUTES[index];
      })

      // In normal layout flow: the last row is never hidden under a floating control.
      Column() {
        ControlLens({ dock: true }) {
          Row({ space: 4 }) {
            this.destination(0, '今日', $r('app.media.ml_today'))
            this.destination(1, '记录', $r('app.media.ml_journal'))
            Button({ type: ButtonType.Circle }) {
              Image($r('app.media.ml_plus')).width(26).height(26).colorFilter(symbolFilter(!this.darkMode))
            }.width(48).height(48).padding(0).margin({ left: 4, right: 4 })
            .enabled(!this.opening).backgroundColor(resolveColors(this.darkMode).ACTION_BG)
            .id('write-entry').accessibilityText('写一条带文字或标签的心情')
            .onClick(() => { this.openEditor(); })
            this.destination(3, '回顾', $r('app.media.ml_insights'))
            this.destination(4, '设置', $r('app.media.ml_settings'))
          }.width('100%').constraintSize({ minHeight: L.TAB_BAR_H }).padding(7)
        }
      }.width('94%').constraintSize({ maxWidth: 540 }).margin({ top: 6, bottom: 10 })
    }
    .width('100%').height('100%').backgroundColor(resolveColors(this.darkMode).BG)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
