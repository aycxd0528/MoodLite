/**
 * MoodWidgetCard — 2×2 桌面情绪小组件 (2.0 今日状态)
 *
 * 仅展示今日心情、连续记录天数和记录入口，整体点击拉起主应用。
 * 支持暗色模式自适应。
 */

const widgetStorage: LocalStorage = new LocalStorage();
const WIDGET_LIGHT_BG: string = '#FAFAFA';
const WIDGET_DARK_BG: string = '#171717';
const WIDGET_LIGHT_SECONDARY: string = '#565656';
const WIDGET_DARK_SECONDARY: string = '#BABABA';

@Entry(widgetStorage)
@Component
struct MoodWidgetCard {
  @LocalStorageProp('moodLabel') moodLabel: string = 'MoodLite';
  @LocalStorageProp('streak') streak: number = 0;
  @LocalStorageProp('todayScore') todayScore: number = 0;
  @LocalStorageProp('darkMode') darkMode: number = 0;

  getFaceIcon(score: number): Resource {
    if (score <= -2) return $r('app.media.ml_face_terrible');
    if (score === -1) return $r('app.media.ml_face_bad');
    if (score === 0)  return $r('app.media.ml_face_neutral');
    if (score === 1)  return $r('app.media.ml_face_good');
    return $r('app.media.ml_face_awesome');
  }

  build() {
    Column({ space: 5 }) {
      Image(this.getFaceIcon(this.todayScore)).width('37%').aspectRatio(1).objectFit(ImageFit.Contain)
      Text(this.moodLabel === 'MoodLite' ? '记下此刻' : this.moodLabel)
        .fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.darkMode ? '#FFFFFF' : '#141414')
      Text(this.streak > 0 ? '连续 ' + this.streak + ' 天' : '轻点打开轻心记')
        .fontSize(12).fontColor(this.darkMode ? WIDGET_DARK_SECONDARY : WIDGET_LIGHT_SECONDARY)
    }
    .width('100%').height('100%').alignItems(HorizontalAlign.Center).justifyContent(FlexAlign.Center)
    .backgroundColor(this.darkMode ? WIDGET_DARK_BG : WIDGET_LIGHT_BG)
    .borderRadius(24)
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { targetPage: 'pages/MainPage', tab: 0 }
      });
    })
  }
}
