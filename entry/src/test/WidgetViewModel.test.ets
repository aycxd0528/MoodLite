import { describe, it, expect } from '@ohos/hypium';
import { snapshotForDay, buildWidgetSummary, WidgetSummary } from '../main/ets/viewmodel/WidgetViewModel';
import { MoodRecord } from '../main/ets/model/MoodRecord';

export default function widgetViewModelTest(): void {
  describe('WidgetViewModel', () => {
    it('doesNotShowYesterdayAsTodayOnAColdCardUpdate', 0, () => {
      const row: MoodRecord = {
        id: 'a', timestamp: 1, dateStr: '2026-12-31', score: 2, text: 'private', tags: [], images: [], location: ''
      };
      const old = buildWidgetSummary([row], new Date(2026, 11, 31), true);
      const summary = snapshotForDay(old, new Date(2027, 0, 1));
      expect(summary.todayMood).assertEqual('--');
      expect(summary.darkMode).assertEqual(1);
      expect(summary.dayKey).assertEqual('2027-01-01');
    });

    it('countsTwoRecordsOnOneDayAsOneRecordDay', 0, () => {
      const records: MoodRecord[] = [
        { id: 'a', timestamp: 2, dateStr: '2026-09-02', score: 2, text: '', tags: [], images: [], location: '' },
        { id: 'b', timestamp: 1, dateStr: '2026-09-02', score: -1, text: '', tags: [], images: [], location: '' },
      ];
      const summary: WidgetSummary = buildWidgetSummary(records, new Date(2026, 8, 2), false);
      expect(summary.recordDays).assertEqual(1);
      expect(summary.happyPercent).assertEqual(50);
      expect(summary.sadPercent).assertEqual(50);
    });
  });
}
