/**
 * StatsContent — 情绪统计看板 (内嵌组件，使用 StatsViewModel 聚合层)
 */

import { MoodRecord, CalendarDayItem } from '../model/MoodRecord';
import { Token, Dark, R, S, F } from '../common/styles';
import { resolveColors } from '../common/ThemeManager';
import { GlassCard } from '../common/components/GlassCard';
import {
  generateCalendarGrid,
  calendarCellRenderKey,
  calcMonthlyStats,
  heatmapColor,
  calcTagDistribution,
  TagDistribution,
  recordsForMonth,
  WEEKDAY_HEADERS,
} from '../viewmodel/StatsViewModel';

const MONTH_NAMES: string[] = ['1月','2月','3月','4月','5月','6月','7月','8月','9月','10月','11月','12月'];

@Component
export struct StatsContent {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('currentTheme') currentTheme: string = 'blossomPink';
  @Prop @Watch('onRecordsChange') records: MoodRecord[] = [];
  @State selectedDay: string = '';
  @State daySummary: string = '';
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

  refresh(): void {
    this.selectedDay = '';
    this.daySummary = '';
    const monthRecords: MoodRecord[] = recordsForMonth(this.records, this.year, this.month);

    this.calendarCells = generateCalendarGrid(this.year, this.month, monthRecords);
    this.tagDistributions = calcTagDistribution(monthRecords);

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

  build() {
    Scroll() {
      Column({ space: S.MD }) {

        // ====== 1. 情绪热力图 ======
        GlassCard() {
          Column() {
            // 月份导航
            Row() {
              Button() { Text('〈').fontSize(F.BODY).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN) }
                .width(48).height(48).accessibilityText('上个月').backgroundColor('transparent').onClick(() => { this.prevMonth(); })
              Blank()
              Text(this.year + '年' + MONTH_NAMES[this.month - 1]).fontSize(18).fontWeight(FontWeight.Bold)
                .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
              Blank()
              Button() { Text('〉').fontSize(F.BODY).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN) }
                .width(48).height(48).accessibilityText('下个月').backgroundColor('transparent').onClick(() => { this.nextMonth(); })
            }
            .width('100%').margin({ bottom: S.SM })

            // 星期表头
            Row() {
              ForEach(WEEKDAY_HEADERS, (day: string) => {
                Column() { Text(day).fontSize(F.SMALL).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY) }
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
                      Column({ space: 4 }) {
                        Text(String(Number(cell.dateStr.slice(-2)))).fontSize(13)
                          .fontWeight(cell.count > 0 ? FontWeight.Bold : FontWeight.Regular)
                          .fontColor(cell.count > 0 ? resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN :
                            resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY)
                        Row().height(6).width('62%').borderRadius(4)
                          .backgroundColor(cell.count === 0 ? Color.Transparent :
                            heatmapColor(cell.moodCode, Math.max(1, Math.abs(cell.avgScore)), true, this.darkMode))
                      }.justifyContent(FlexAlign.Center).width('100%').height('100%')
                    }
                    .padding(0).width('100%').height('100%').borderRadius(10)
                    .backgroundColor(this.selectedDay === cell.dateStr ?
                      resolveColors(this.darkMode, this.currentTheme).PINK_LIGHT : Color.Transparent)
                    .accessibilityText(this.describe(cell))
                    .onClick(() => {
                      this.selectedDay = cell.dateStr;
                      this.daySummary = this.describe(cell);
                    })
                  }
                }
              }, (cell: CalendarDayItem) => calendarCellRenderKey(cell))
            }
            .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
            .rowsTemplate('1fr 1fr 1fr 1fr 1fr 1fr')
            .width('100%').height(288).margin({ top: S.XS })

            Text(this.daySummary || (this.recordDays > 0 ? '选一天，查看记录数和心情' : '这个月还没有记录'))
              .fontSize(F.CAPTION).fontWeight(FontWeight.Medium).textAlign(TextAlign.Center)
              .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
              .width('100%').constraintSize({ minHeight: 44 })
              .backgroundColor(resolveColors(this.darkMode, this.currentTheme).BG)
              .borderRadius(R.SMALL).margin({ top: S.XS })

          }
          .width('100%')
        }

        // ====== 2. 本月情绪概览 ======
        GlassCard() {
          Column() {
            Text('本月情绪概览').fontSize(F.BODY).fontWeight(FontWeight.Bold)
              .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN).margin({ bottom: S.MD })

            Row() {
              // 愉悦
              Column() {
                Image($r('app.media.ic_face_good')).width(32).height(32).objectFit(ImageFit.Contain)
                Text(this.happyPercent + '%').fontSize(20).fontWeight(FontWeight.Bold)
                  .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN).margin({ top: S.XS })
                Text('愉悦').fontSize(12).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY).margin({ top: 2 })
                Stack({ alignContent: Alignment.Start }) {
                  Column().width(40).height(4).backgroundColor(this.darkMode ? Dark.BAR_TRACK : Token.BAR_TRACK).borderRadius(2)
                  Column().width(40 * this.happyPercent / 100).height(4).backgroundColor(resolveColors(this.darkMode, this.currentTheme).PINK).borderRadius(2)
                }.margin({ top: S.XS })
              }.alignItems(HorizontalAlign.Center).layoutWeight(1)

              Divider().vertical(true).height(60).color(this.darkMode ? Dark.DIVIDER : Token.DIVIDER)

              // 低落
              Column() {
                Image($r('app.media.ic_face_bad')).width(32).height(32).objectFit(ImageFit.Contain)
                Text(this.sadPercent + '%').fontSize(20).fontWeight(FontWeight.Bold)
                  .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN).margin({ top: S.XS })
                Text('低落').fontSize(12).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY).margin({ top: 2 })
                Stack({ alignContent: Alignment.Start }) {
                  Column().width(40).height(4).backgroundColor(this.darkMode ? Dark.BAR_TRACK : Token.BAR_TRACK).borderRadius(2)
                  Column().width(40 * this.sadPercent / 100).height(4)
                    .backgroundColor(resolveColors(this.darkMode, this.currentTheme).BLUE_DEEP).borderRadius(2)
                }.margin({ top: S.XS })
              }.alignItems(HorizontalAlign.Center).layoutWeight(1)

              Divider().vertical(true).height(60).color(this.darkMode ? Dark.DIVIDER : Token.DIVIDER)

              // 平静
              Column() {
                Image($r('app.media.ic_face_neutral')).width(32).height(32).objectFit(ImageFit.Contain)
                Text(this.neutralPercent + '%').fontSize(20).fontWeight(FontWeight.Bold)
                  .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN).margin({ top: S.XS })
                Text('平静').fontSize(12).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY).margin({ top: 2 })
                Stack({ alignContent: Alignment.Start }) {
                  Column().width(40).height(4).backgroundColor(this.darkMode ? Dark.BAR_TRACK : Token.BAR_TRACK).borderRadius(2)
                  Column().width(40 * this.neutralPercent / 100).height(4).backgroundColor(this.darkMode ? Dark.BAR_NEUTRAL : Token.BAR_NEUTRAL).borderRadius(2)
                }.margin({ top: S.XS })
              }.alignItems(HorizontalAlign.Center).layoutWeight(1)

              Divider().vertical(true).height(60).color(this.darkMode ? Dark.DIVIDER : Token.DIVIDER)

              // 记录天数
              Column() {
                Image($r('app.media.bullseye')).width(32).height(32).objectFit(ImageFit.Contain)
                Text(String(this.recordDays)).fontSize(20).fontWeight(FontWeight.Bold)
                  .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN).margin({ top: S.XS })
                Text('记录天数').fontSize(12).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY).margin({ top: 2 })
              }.alignItems(HorizontalAlign.Center).layoutWeight(1)
            }
            .width('100%').alignItems(VerticalAlign.Top)
          }
          .width('100%')
        }

        // ====== 3. 情绪场景分布 ======
        if (this.tagDistributions.length > 0) {
          GlassCard() {
            Column() {
              Text('情绪场景分布').fontSize(F.BODY).fontWeight(FontWeight.Bold)
                .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN).margin({ bottom: S.MD })

              ForEach(this.tagDistributions, (td: TagDistribution) => {
                Row() {
                  Text(td.tag)
                    .fontSize(F.CAPTION).fontWeight(FontWeight.Medium)
                    .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
                    .width('32%').maxLines(2).textOverflow({ overflow: TextOverflow.Ellipsis })

                  Column() {
                    Row() {
                      Column()
                        .height(8)
                        .width(Math.max(3, Math.round(100 * td.count / this.tagDistributions[0].count)) + '%')
                        .backgroundColor(
                          td.avgScore >= 0.5 ? resolveColors(this.darkMode, this.currentTheme).PINK
                          : td.avgScore <= -0.5 ? resolveColors(this.darkMode, this.currentTheme).BLUE_DEEP
                          : (this.darkMode ? Dark.BAR_NEUTRAL : Token.BAR_NEUTRAL)
                        )
                        .borderRadius(4)
                    }
                    .width('100%').height(8)
                    .backgroundColor(this.darkMode ? Dark.BAR_TRACK : Token.BAR_TRACK)
                    .borderRadius(4)
                  }
                  .margin({ left: S.SM }).layoutWeight(1)

                  Column() {
                    Text(td.count + '次').fontSize(F.SMALL).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
                    Text((td.avgScore >= 0 ? '+' : '') + td.avgScore.toFixed(1))
                      .fontSize(F.TINY)
                      .fontColor(
                        td.avgScore >= 0.5 ? resolveColors(this.darkMode, this.currentTheme).ACCENT_TEXT
                        : td.avgScore <= -0.5 ? resolveColors(this.darkMode, this.currentTheme).BLUE_DEEP
                        : resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY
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
    .width('100%').scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring).align(Alignment.TopStart)
  }
}
