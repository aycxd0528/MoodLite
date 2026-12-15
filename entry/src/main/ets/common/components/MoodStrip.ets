import { Mood, R } from '../styles';
import { resolveColors } from '../ThemeManager';
import { getMoodIconResource } from '../../model/MoodRecord';

/** One Vocabulary, two actions. Home commits; the editor only selects. */
@Component
export struct MoodStrip {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('currentTheme') currentTheme: string = 'blossomPink';
  @Prop active: number = 99;
  @Prop busy: boolean = false;
  @Prop immediate: boolean = false;
  onChoose: (score: number) => void = () => {};
  private readonly scores: number[] = [-2, -1, 0, 1, 2];

  build() {
    Row({ space: 2 }) {
      ForEach(this.scores, (score: number) => {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Column({ space: 7 }) {
            Image(getMoodIconResource(score))
              .width(38).height(38).sourceSize({ width: 144, height: 144 }).objectFit(ImageFit.Contain)
              .scale({ x: this.active === score ? 1.08 : 1, y: this.active === score ? 1.08 : 1 })
              .animation({ duration: 170, curve: Curve.EaseOut })
            Text(Mood.LABELS[score + 2])
              .fontSize(13).fontWeight(this.active === score ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.active === score ? resolveColors(this.darkMode, this.currentTheme).ACCENT_TEXT
                : resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
              .textAlign(TextAlign.Center)
          }.width('100%').padding({ top: 13, bottom: 11 })
        }
        .layoutWeight(1).padding(0).borderRadius(R.SMALL + 4)
        .backgroundColor(this.active === score ? resolveColors(this.darkMode, this.currentTheme).PINK_LIGHT : Color.Transparent)
        .border({ width: this.active === score ? 1.5 : 0,
          color: resolveColors(this.darkMode, this.currentTheme).ACCENT_TEXT })
        .enabled(!this.busy)
        .id((this.immediate ? 'quick-' : 'choose-') + String(score + 2))
        .accessibilityText((this.immediate ? '立即记录，' : '选择，') + Mood.LABELS[score + 2] +
          (this.active === score ? '，已选中' : ''))
        .onClick(() => { if (!this.busy) this.onChoose(score); })
      }, (score: number) => score.toString())
    }.width('100%').alignItems(VerticalAlign.Top)
  }
}
