import { Mood, R } from '../styles';
import { resolveColors } from '../ThemeManager';
import { getMoodIconResource } from '../../model/MoodRecord';

/** One Vocabulary, two actions. Home commits; the editor only selects. */
@Component
export struct MoodStrip {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;
  @State pressed: number = 99;
  @Prop active: number = 99;
  @Prop busy: boolean = false;
  @Prop immediate: boolean = false;
  onChoose: (score: number) => void = () => {};
  private readonly scores: number[] = [-2, -1, 0, 1, 2];

  private scaleFor(score: number): number {
    if (this.reduceMotion) return 1;
    if (this.pressed === score) return 0.91;
    return this.active === score ? 1.08 : 1;
  }

  build() {
    Row({ space: 2 }) {
      ForEach(this.scores, (score: number) => {
        Button({ type: ButtonType.Normal, stateEffect: true }) {
          Column({ space: 7 }) {
            Image(getMoodIconResource(score))
              .width(40).height(40).objectFit(ImageFit.Contain)
              .scale({ x: this.scaleFor(score), y: this.scaleFor(score) })
              .animation({ duration: this.reduceMotion ? 0 : (this.pressed === score ? 75 : 175), curve: Curve.EaseOut })
            Text(Mood.LABELS[score + 2])
              .fontSize(13).fontWeight(this.active === score ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.active === score ? resolveColors(this.darkMode).ACCENT_TEXT
                : resolveColors(this.darkMode).TEXT_MAIN)
              .textAlign(TextAlign.Center)
          }.width('100%').padding({ top: 13, bottom: 11 })
        }
        .layoutWeight(1).padding(0).constraintSize({ minWidth: 44, minHeight: 86 }).borderRadius(R.SMALL + 4)
        .backgroundColor(this.active === score ? resolveColors(this.darkMode).SELECTED_BG : Color.Transparent)
        .border({ width: this.active === score ? 1.7 : 0,
          color: resolveColors(this.darkMode).ACCENT_TEXT })
        .enabled(!this.busy)
        .id((this.immediate ? 'quick-' : 'choose-') + String(score + 2))
        .accessibilityText((this.immediate ? '立即记录，' : '选择，') + Mood.LABELS[score + 2] +
          (this.active === score ? '，已选中' : ''))
        .onTouch((event: TouchEvent) => {
          if (event.type === TouchType.Down && !this.busy) this.pressed = score;
          if (event.type === TouchType.Up || event.type === TouchType.Cancel) this.pressed = 99;
        })
        .onClick(() => { if (!this.busy) this.onChoose(score); })
      }, (score: number) => score.toString())
    }.width('100%').alignItems(VerticalAlign.Top)
  }
}
