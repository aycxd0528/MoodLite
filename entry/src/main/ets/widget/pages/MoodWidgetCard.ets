/**
 * MoodWidgetCard — 2×2 桌面情绪小组件 (2.0 今日状态)
 *
 * 仅展示今日心情、连续记录天数和记录入口，整体点击拉起主应用。
 * 支持暗色模式自适应。
 */

const widgetStorage: LocalStorage = new LocalStorage();
const WIDGET_LIGHT_BG: string = '#FFF7F9';
const WIDGET_DARK_BG: string = '#1E1E32';
const WIDGET_LIGHT_SECONDARY: string = '#5F6B7A';
const WIDGET_DARK_SECONDARY: string = '#B4B7C5';

@Entry(widgetStorage)
@Component
struct MoodWidgetCard {
  @LocalStorageProp('moodLabel') moodLabel: string = 'MoodLite';
  @LocalStorageProp('streak') streak: number = 0;
  @LocalStorageProp('todayScore') todayScore: number = 0;
  @LocalStorageProp('darkMode') darkMode: number = 0;

  getFaceIcon(score: number): Resource {
    if (score <= -2) return $r('app.media.ic_face_terrible');
    if (score === -1) return $r('app.media.ic_face_bad');
    if (score === 0)  return $r('app.media.ic_face_neutral');
    if (score === 1)  return $r('app.media.ic_face_good');
    return $r('app.media.ic_face_awesome');
  }

  build() {
    Stack() {
      // 装饰光晕
      Column()
        .width('70%').height('70%')
        .backgroundColor(this.darkMode ? 'rgba(255, 255, 255, 0.04)' : 'rgba(255, 139, 167, 0.06)')
        .borderRadius(360)
        .blendMode(BlendMode.SRC_OVER)
        .position({ x: '-15%', y: '-15%' })

      // 毛玻璃卡片
      Column() {
        Blank()

        Image(this.getFaceIcon(this.todayScore))
          .width(72).height(72)
          .objectFit(ImageFit.Contain)
          .margin({ bottom: 6 })

        Text(this.moodLabel === 'MoodLite' ? '记下此刻' : this.moodLabel)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.darkMode ? '#E8E8EC' : '#1A1A1A')
          .opacity(0.85)

        if (this.streak > 0) {
          Text('连续 ' + this.streak + ' 天')
            .fontSize(11)
            .fontColor(this.darkMode ? WIDGET_DARK_SECONDARY : WIDGET_LIGHT_SECONDARY)
            .margin({ top: 3 })
        } else {
          Text('轻点打开轻心记').fontSize(11)
            .fontColor(this.darkMode ? WIDGET_DARK_SECONDARY : WIDGET_LIGHT_SECONDARY)
            .margin({ top: 3 })
        }

        Blank()
      }
      .width('100%').height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.darkMode ? 'rgba(255, 255, 255, 0.08)' : 'rgba(255, 255, 255, 0.12)')
      .backdropBlur(20)
      .border({
        width: 0.5,
        color: this.darkMode ? 'rgba(255, 255, 255, 0.10)' : 'rgba(255, 255, 255, 0.20)',
      })
      .borderRadius(24)
    }
    .width('100%').height('100%')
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
