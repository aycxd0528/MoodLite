/**
 * StatsContent — 情绪统计看板 (内嵌组件，使用 StatsViewModel 聚合层)
 */

import { MoodRecord, CalendarDayItem, getMoodIconResource, recordsByKind } from '../model/MoodRecord';
import { R, S, F, Mood } from '../common/styles';
import { resolveColors, symbolFilter } from '../common/ThemeManager';
import { GlassCard } from '../common/components/GlassCard';
import DataManager from '../data/DataManager';
import {
  generateCalendarGrid,
  calendarCellRenderKey,
  calcMonthlyStats,
  calcTagDistribution,
  TagDistribution,
  WEEKDAY_HEADERS,
} from '../viewmodel/StatsViewModel';

const MONTH_NAMES: string[] = ['1月','2月','3月','4月','5月','6月','7月','8月','9月','10月','11月','12月'];

@Component
export struct StatsContent {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;
  @Prop @Watch('onRecordsChange') revision: number = -1;
  @State selectedDay: string = '';
  @State daily: boolean = false;
  @State momentCount: number = 0;
  @State dayCount: number = 0;
  @State commonFeelings: string = '';
  private choseScope: boolean = false;
  @State daySummary: string = '';
  @State dayRows: MoodRecord[] = [];
  @State year: number = new Date().getFullYear();
  @State month: number = new Date().getMonth() + 1;
  @State calendarCells: CalendarDayItem[] = [];
  @State happyPercent: number = 0;
  @State sadPercent: number = 0;
  @State neutralPercent: number = 0;
  @State recordDays: number = 0;
  @State tagDistributions: TagDistribution[] = [];

  aboutToAppear(): void { this.refresh(); }

  onRecordsChange(): void { this.refresh(); }

  showScope(daily: boolean): void {
    this.choseScope = true;
    this.daily = daily;
    this.refresh();
  }

  refresh(): void {
    const monthRows = DataManager.monthSnapshot(this.year, this.month);
    this.dayCount = recordsByKind(monthRows, true).length;
    this.momentCount = monthRows.length - this.dayCount;
    if (!this.choseScope && monthRows.length > 0) this.daily = this.momentCount === 0;
    const monthRecords = recordsByKind(monthRows, this.daily);
    this.commonFeelings = calcTagDistribution(monthRecords, true).slice(0, 3)
      .map((item: TagDistribution) => item.tag + ' ' + item.count + ' 次').join('   ·   ');

    this.calendarCells = generateCalendarGrid(this.year, this.month, monthRecords);
    this.tagDistributions = calcTagDistribution(monthRecords);
    const selected = this.calendarCells.find((cell: CalendarDayItem) => cell.isCurrentMonth && cell.dateStr === this.selectedDay);
    if (selected) this.selectDay(selected);
    else {
      this.selectedDay = '';
      this.daySummary = '';
      this.dayRows = [];
    }

    const monthlyStats = calcMonthlyStats(this.year, this.month, monthRecords);
    const totalRecords = monthlyStats.happyRecords + monthlyStats.neutralRecords + monthlyStats.sadRecords;
    if (totalRecords > 0) {
      this.happyPercent = Math.round((monthlyStats.happyRecords / totalRecords) * 100);
      this.sadPercent = Math.round((monthlyStats.sadRecords / totalRecords) * 100);
      this.neutralPercent = Math.max(0, 100 - this.happyPercent - this.sadPercent);
    } else {
      this.happyPercent = 0;
      this.sadPercent = 0;
      this.neutralPercent = 0;
    }
    this.recordDays = monthlyStats.totalDays;
  }

  private selectDay(cell: CalendarDayItem): void {
    if (!cell.isCurrentMonth) return;
    this.selectedDay = cell.dateStr;
    this.daySummary = this.describe(cell);
    this.dayRows = recordsByKind(DataManager.todaySnapshot(cell.dateStr), this.daily);
  }

  private time(stamp: number): string {
    const date = new Date(stamp);
    return String(date.getHours()).padStart(2, '0') + ':' + String(date.getMinutes()).padStart(2, '0');
  }

  private dayInk(cell: CalendarDayItem): string {
    const ink = resolveColors(this.darkMode);
    if (cell.moodCode === 1) return ink.MOOD_LOW;
    if (cell.moodCode === 2) return ink.MOOD_CALM;
    if (cell.moodCode === 3) return ink.ACCENT_TEXT;
    if (cell.moodCode === 4) return ink.MOOD_MIXED;
    return ink.TEXT_MAIN;
  }

  private dayMark(cell: CalendarDayItem): string {
    const marks: string[] = ['', '−', '○', '+', '±'];
    return marks[cell.moodCode];
  }

  private describe(cell: CalendarDayItem): string {
    if (!cell.isCurrentMonth) return '';
    const date = this.month + '月' + Number(cell.dateStr.slice(-2)) + '日';
    if (cell.count === 0) return date + '，没有记录';
    const labels: string[] = ['', '低落', '平静', '愉悦', '混合'];
    return date + ' · ' + cell.count + ' 条 · ' + labels[cell.moodCode];
  }

  prevMonth(): void {
    if (this.month === 1) { this.month = 12; this.year--; } else this.month--;
    this.refresh();
  }

  nextMonth(): void {
    if (this.month === 12) { this.month = 1; this.year++; } else this.month++;
    this.refresh();
  }

  private scopeLabel(daily: boolean): string {
    return daily ? '整天 · ' + this.dayCount + ' 天' : '此刻 · ' + this.momentCount + ' 条';
  }

  @Builder
  scopeButton(daily: boolean) {
    Button({ type: ButtonType.Normal }) {
      Text((this.daily === daily ? '✓ ' : '') + this.scopeLabel(daily))
        .fontSize(F.CAPTION).fontWeight(this.daily === daily ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.daily === daily ? resolveColors(this.darkMode).ACCENT_TEXT :
          resolveColors(this.darkMode).TEXT_GRAY).textAlign(TextAlign.Center)
    }
    .layoutWeight(1).constraintSize({ minHeight: 44 }).padding(6).borderRadius(14)
    .backgroundColor(this.daily === daily ? resolveColors(this.darkMode).SELECTED_BG : Color.Transparent)
    .accessibilityText(this.scopeLabel(daily) + (this.daily === daily ? '，已选中' : '，未选中'))
    .id(daily ? 'review-day' : 'review-moment')
    .onClick(() => { this.showScope(daily); })
  }

  @Builder
  statLine(title: string, value: string, icon: Resource, template: boolean) {
    Row({ space: 12 }) {
      Image(icon).width(28).height(28).colorFilter(symbolFilter(template && this.darkMode))
      Text(title).fontSize(F.BODY).fontColor(resolveColors(this.darkMode).TEXT_MAIN).layoutWeight(1)
      Text(value).fontSize(F.BODY).fontWeight(FontWeight.Medium).fontColor(resolveColors(this.darkMode).TEXT_MAIN)
    }.width('100%').constraintSize({ minHeight: 46 })
  }

  build() {
    Scroll() {
      Column({ space: S.MD }) {

        // ====== 1. 情绪热力图 ======
        GlassCard() {
          Column() {
            // 月份导航
            Row() {
              Button() { Text('〈').fontSize(F.BODY).fontColor(resolveColors(this.darkMode).TEXT_MAIN) }
                .width(48).height(48).accessibilityText('上个月').backgroundColor('transparent').onClick(() => { this.prevMonth(); })
              Text(this.year + '年' + MONTH_NAMES[this.month - 1]).fontSize(18).fontWeight(FontWeight.Bold)
                .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                .layoutWeight(1).textAlign(TextAlign.Center)
              Button() { Text('〉').fontSize(F.BODY).fontColor(resolveColors(this.darkMode).TEXT_MAIN) }
                .width(48).height(48).accessibilityText('下个月').backgroundColor('transparent').onClick(() => { this.nextMonth(); })
            }
            .width('100%').margin({ bottom: S.SM })

            Row({ space: 4 }) {
              this.scopeButton(false)
              this.scopeButton(true)
            }.width('100%').margin({ bottom: S.SM })

            // 星期表头
            Row() {
              ForEach(WEEKDAY_HEADERS, (day: string) => {
                Column() { Text(day).fontSize(F.SMALL).fontColor(resolveColors(this.darkMode).TEXT_GRAY) }
                .layoutWeight(1).alignItems(HorizontalAlign.Center)
              }, (day: string) => day)
            }
            .width('100%')

            // A numeral and a spoken summary complement the color, never a color-only control.
            Grid() {
              ForEach(this.calendarCells, (cell: CalendarDayItem) => {
                GridItem() {
                  if (cell.isCurrentMonth) {
                    Button({ type: ButtonType.Normal }) {
                      Column({ space: 1 }) {
                        Text(String(Number(cell.dateStr.slice(-2)))).fontSize(13)
                          .fontWeight(cell.count > 0 ? FontWeight.Bold : FontWeight.Regular)
                          .fontColor(cell.count > 0 ? resolveColors(this.darkMode).TEXT_MAIN :
                            resolveColors(this.darkMode).TEXT_GRAY)
                        Text(this.dayMark(cell)).fontSize(12).fontWeight(FontWeight.Bold)
                          .fontColor(this.dayInk(cell))
                      }.justifyContent(FlexAlign.Center).width('100%').height('100%')
                    }
                    .padding(0).width('100%').height('100%').borderRadius(10)
                    .backgroundColor(this.selectedDay === cell.dateStr ?
                      resolveColors(this.darkMode).SELECTED_BG : Color.Transparent)
                    .accessibilityText(this.describe(cell))
                    .onClick(() => {
                      this.selectDay(cell);
                    })
                  }
                }
              }, (cell: CalendarDayItem) => calendarCellRenderKey(cell))
            }
            .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
            .rowsTemplate('1fr 1fr 1fr 1fr 1fr 1fr')
            .width('100%').height(300).margin({ top: S.XS })

            Text(this.daySummary || (this.recordDays > 0 ? '+ 愉悦   ○ 平静   − 低落   ± 混合' : (this.daily ? '本月还没记整天的心情' : '本月还没记此刻的情绪')))
              .fontSize(F.CAPTION).fontWeight(FontWeight.Medium).textAlign(TextAlign.Center)
              .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
              .width('100%').constraintSize({ minHeight: 44 })
              .backgroundColor(resolveColors(this.darkMode).BG)
              .borderRadius(R.SMALL).margin({ top: S.XS })

            ForEach(this.dayRows, (row: MoodRecord) => {
              Button({ type: ButtonType.Normal }) {
                Row({ space: 10 }) {
                  Image(getMoodIconResource(row.score)).width(28).height(28)
                  Text(Mood.LABELS[row.score + 2]).layoutWeight(1).fontSize(F.BODY)
                    .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                  Text(row.daily ? '整天' : this.time(row.timestamp)).fontSize(F.CAPTION).fontColor(resolveColors(this.darkMode).TEXT_GRAY)
                  Image($r('app.media.ml_next')).width(16).height(16).colorFilter(symbolFilter(this.darkMode))
                }.width('100%').constraintSize({ minHeight: 50 })
              }.padding(0).width('100%').backgroundColor(Color.Transparent)
              .accessibilityText((row.daily ? '整天' : this.time(row.timestamp)) + '，' + Mood.LABELS[row.score + 2] + '，查看详情')
              .onClick(() => {
                this.getUIContext().getRouter().pushUrl({ url: 'pages/EntryDetail',
                  params: { fromTab: 3, recordId: row.id } });
              })
            }, (row: MoodRecord) => row.id + ':' + row.score + ':' + row.timestamp)

          }
          .width('100%')
        }

        // ====== 2. 本月情绪概览 ======
        GlassCard() {
          Column() {
            Text(this.daily ? '本月 · 整天的心情' : '本月 · 此刻的情绪').fontSize(F.BODY).fontWeight(FontWeight.Bold)
              .fontColor(resolveColors(this.darkMode).TEXT_MAIN).margin({ bottom: S.MD })

            this.statLine('记录天数', this.recordDays + ' 天', $r('app.media.ml_calendar'), true)
            this.statLine('愉悦', this.happyPercent + '%', $r('app.media.ml_face_good'), false)
            this.statLine('平静', this.neutralPercent + '%', $r('app.media.ml_face_neutral'), false)
            this.statLine('低落', this.sadPercent + '%', $r('app.media.ml_face_bad'), false)
            if (this.commonFeelings) {
              Text('常见感受').width('100%').fontSize(F.CAPTION).margin({ top: S.SM })
                .fontColor(resolveColors(this.darkMode).TEXT_GRAY)
              Text(this.commonFeelings).width('100%').fontSize(F.BODY).margin({ top: S.XS })
                .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
            }
          }
          .width('100%')
        }

        // ====== 3. 情绪场景分布 ======
        if (this.tagDistributions.length > 0) {
          GlassCard() {
            Column() {
              Text('常提到的事').fontSize(F.BODY).fontWeight(FontWeight.Bold)
                .fontColor(resolveColors(this.darkMode).TEXT_MAIN).margin({ bottom: S.MD })

              ForEach(this.tagDistributions, (td: TagDistribution) => {
                Row() {
                  Text(td.tag)
                    .fontSize(F.CAPTION).fontWeight(FontWeight.Medium)
                    .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                    .width('32%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })

                  Column() {
                    Row() {
                      Column()
                        .height(8)
                        .width(Math.max(3, Math.round(100 * td.count / this.tagDistributions[0].count)) + '%')
                        .backgroundColor(
                          td.avgScore >= 0.5 ? resolveColors(this.darkMode).ACCENT_TEXT
                          : td.avgScore <= -0.5 ? resolveColors(this.darkMode).MOOD_LOW
                          : resolveColors(this.darkMode).MOOD_CALM
                        )
                        .borderRadius(4)
                    }
                    .width('100%').height(8)
                    .backgroundColor(resolveColors(this.darkMode).BAR_TRACK)
                    .borderRadius(4)
                  }
                  .margin({ left: S.SM }).layoutWeight(1)

                  Column() {
                    Text(td.count + '次').fontSize(F.SMALL).fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                    Text((td.avgScore >= 0 ? '+' : '') + td.avgScore.toFixed(1))
                      .fontSize(F.TINY)
                      .fontColor(
                        td.avgScore >= 0.5 ? resolveColors(this.darkMode).ACCENT_TEXT
                        : td.avgScore <= -0.5 ? resolveColors(this.darkMode).MOOD_LOW
                        : resolveColors(this.darkMode).MOOD_CALM
                      )
                  }
                  .alignItems(HorizontalAlign.End).width(48)
                }
                .width('100%').margin({ bottom: S.SM })
              }, (td: TagDistribution) => td.tag + ':' + td.count + ':' + td.avgScore)
            }
            .width('100%')
          }
        }

        Row().width('100%').height(S.BOTTOM_BREATH)
      }
      .padding({ left: 16, right: 16, top: S.XS })
    }
    .width('100%').layoutWeight(1).scrollBar(BarState.Off).edgeEffect(this.reduceMotion ? EdgeEffect.None : EdgeEffect.Spring).align(Alignment.TopStart)
  }
}
