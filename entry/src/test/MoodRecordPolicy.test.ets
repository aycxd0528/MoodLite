import { describe, it, expect } from '@ohos/hypium';
import { buildEditedMoodRecord, parseMoodRecords, createMoodEntry, TapGuard, readLegacyJournal } from '../main/ets/model/MoodRecordPolicy';
import { MoodRecord } from '../main/ets/model/MoodRecord';

export default function moodRecordPolicyTest(): void {
  describe('MoodRecordPolicy', () => {
    it('keepsAnExplicitNeutralWithoutTextAndRejectsUnknownScores', 0, () => {
      const neutral = createMoodEntry(0, '', [], new Date(2026, 11, 31, 23, 59).getTime());
      expect(neutral !== null).assertTrue();
      if (neutral !== null) {
        expect(neutral.score).assertEqual(0);
        expect(neutral.text).assertEqual('');
        expect(neutral.dateStr).assertEqual('2026-12-31');
      }
      expect(createMoodEntry(3, '', []) === null).assertTrue();
    });

    it('retriesFailedSavesButSuppressesDoubleTaps', 0, () => {
      const guard = new TapGuard();
      expect(guard.begin(1000)).assertTrue();
      expect(guard.begin(2000)).assertFalse();
      guard.end(false, 2050);
      expect(guard.begin(2051)).assertTrue();
      guard.end(true, 2100);
      expect(guard.begin(2101)).assertFalse();
      expect(guard.begin(3000)).assertTrue();
    });

    it('migrationRejectsPartialInputInsteadOfSilentlyDroppingRows', 0, () => {
      let refused = false;
      try {
        readLegacyJournal('[null]');
      } catch (_err) {
        refused = true;
      }
      expect(refused).assertTrue();
    });

    it('normalizesLegacyRecordsAndSortsNewestFirst', 0, () => {
      const raw: string = '[{"id":"old","timestamp":100,"dateStr":"2026-09-01","score":8,"text":"a"},' +
        '{"id":"","timestamp":200,"dateStr":"2026-09-02","score":0,"text":"bad"},' +
        '{"id":"new","timestamp":300,"dateStr":"2026-09-03","score":1.6,"text":"b","tags":["工作"]}]';
      const records: MoodRecord[] = parseMoodRecords(raw);
      expect(records.length).assertEqual(2);
      expect(records[0].id).assertEqual('new');
      expect(records[0].score).assertEqual(2);
      expect(records[0].images.length).assertEqual(0);
      expect(records[0].location).assertEqual('');
      expect(records[1].score).assertEqual(2);
    });

    it('returnsEmptyListForMalformedJson', 0, () => {
      expect(parseMoodRecords('{broken').length).assertEqual(0);
    });

    it('preservesValidRecordsAroundNullAndOtherInvalidEntries', 0, () => {
      const raw: string = '[{"id":"older","timestamp":100,"dateStr":"2026-09-01",' +
        '"score":-1,"text":"keep older","tags":["休息"]},' +
        'null,42,true,"invalid",[],{},' +
        '{"id":"newer","timestamp":300,"dateStr":"2026-09-03",' +
        '"score":2,"text":"keep newer","tags":["工作"]}]';
      const records: MoodRecord[] = parseMoodRecords(raw);
      expect(records.length).assertEqual(2);
      expect(records[0].id).assertEqual('newer');
      expect(records[0].text).assertEqual('keep newer');
      expect(records[0].tags[0]).assertEqual('工作');
      expect(records[1].id).assertEqual('older');
      expect(records[1].text).assertEqual('keep older');
      expect(records[1].tags[0]).assertEqual('休息');
    });

    it('rejectsImpossibleCalendarDates', 0, () => {
      const raw: string = '[{"id":"bad-date","timestamp":100,"dateStr":"2026-02-30",' +
        '"score":0,"text":""}]';
      expect(parseMoodRecords(raw).length).assertEqual(0);
    });

    it('preservesIdentityAndCompatibilityFieldsWhenEditing', 0, () => {
      const original: MoodRecord = {
        id: 'r1', timestamp: 123, dateStr: '2026-08-03', score: -1,
        text: 'old', tags: ['旧'], images: ['sandbox://legacy'], location: 'legacy',
      };
      const edited: MoodRecord = buildEditedMoodRecord(original, 2, 'new', ['新']);
      expect(edited.id).assertEqual('r1');
      expect(edited.timestamp).assertEqual(123);
      expect(edited.dateStr).assertEqual('2026-08-03');
      expect(edited.images[0]).assertEqual('sandbox://legacy');
      expect(edited.location).assertEqual('legacy');
      expect(edited.score).assertEqual(2);
      expect(edited.text).assertEqual('new');
    });
  });
}
