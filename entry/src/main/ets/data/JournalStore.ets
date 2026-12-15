import relationalStore from '@ohos.data.relationalStore';
import dataPreferences from '@ohos.data.preferences';
import { MoodRecord } from '../model/MoodRecord';
import { checkedJournalRow, readLegacyJournal } from '../model/MoodRecordPolicy';

const SELECT_ROWS = 'SELECT id, payload FROM journal ORDER BY stamp DESC, id ASC';
const MIGRATED_KEY = 'journal_v2_ready';

/**
 * The private journal never shares a database with the widget extension.
 * V1 Preferences is a read-only migration source. Only the RDB marker in the
 * same transaction as the records can certify a completed import.
 */
export class JournalStore {
  private db: relationalStore.RdbStore | null = null;
  private markerDirty: boolean = false;

  async open(context: Context, preferences: dataPreferences.Preferences): Promise<MoodRecord[]> {
    const config: relationalStore.StoreConfig = {
      name: 'moodlite_journal.db', securityLevel: relationalStore.SecurityLevel.S3,
    };
    const db: relationalStore.RdbStore = await relationalStore.getRdbStore(context, config);
    await db.executeSql('CREATE TABLE IF NOT EXISTS journal (id TEXT PRIMARY KEY NOT NULL, stamp INTEGER NOT NULL, payload TEXT NOT NULL)');
    await db.executeSql('CREATE INDEX IF NOT EXISTS journal_stamp ON journal(stamp DESC, id ASC)');
    await db.executeSql('CREATE TABLE IF NOT EXISTS journal_meta (version INTEGER PRIMARY KEY)');
    const check = await db.querySql('SELECT version FROM journal_meta WHERE version = 2');
    let imported: boolean = false;
    try {
      imported = check.goToFirstRow();
    } finally {
      check.close();
    }
    const marker = await preferences.get(MIGRATED_KEY, false);
    if (typeof marker !== 'boolean') throw new Error('Journal metadata unavailable');
    const hasUsedV2: boolean = marker;
    if (!imported) {
      if (hasUsedV2) throw new Error('Journal unavailable, refusing to restore stale backup');
      const raw = await preferences.get('records', '[]');
      if (typeof raw !== 'string') throw new Error('Legacy journal has the wrong type');
      const original: MoodRecord[] = readLegacyJournal(raw);
      await this.importAll(db, original);
    }
    // If this flush fails, no writes are enabled. A retry sees the RDB marker.
    if (!hasUsedV2 || this.markerDirty) {
      this.markerDirty = true;
      await preferences.put(MIGRATED_KEY, true);
      await preferences.flush();
      this.markerDirty = false;
    }
    const records = this.readRows(await db.querySql(SELECT_ROWS));
    this.db = db;
    return records;
  }

  private async importAll(db: relationalStore.RdbStore, original: MoodRecord[]): Promise<void> {
    // Store-level queries can be routed to a reader that cannot see pending
    // batches. Keep insertion, exact readback and the marker on one writer.
    const tx = await db.createTransaction();
    try {
      const expected: Map<string, string> = new Map<string, string>();
      const batch: relationalStore.ValuesBucket[] = [];
      for (const record of original) {
        const payload = JSON.stringify(record);
        expected.set(record.id, payload);
        batch.push({ id: record.id, stamp: record.timestamp, payload: payload });
        if (batch.length === 128) {
          await tx.batchInsert('journal', batch);
          batch.length = 0;
        }
      }
      if (batch.length > 0) await tx.batchInsert('journal', batch);
      const actual: MoodRecord[] = this.readRows(await tx.querySql(SELECT_ROWS));
      if (actual.length !== expected.size) throw new Error('Journal count mismatch');
      for (const row of actual) {
        if (expected.get(row.id) !== JSON.stringify(row)) throw new Error('Journal mismatch');
      }
      await tx.insert('journal_meta', { version: 2 });
      await tx.commit();
    } catch (_err) {
      await tx.rollback();
      throw new Error('Journal import rolled back');
    }
  }

  private readRows(cursor: relationalStore.ResultSet): MoodRecord[] {
    const result: MoodRecord[] = [];
    try {
      const count = cursor.rowCount;
      const key: number = cursor.getColumnIndex('id');
      const value: number = cursor.getColumnIndex('payload');
      if (cursor.goToFirstRow()) {
        do {
          const record = checkedJournalRow(JSON.parse(cursor.getString(value)) as Object);
          if (!record || record.id !== cursor.getString(key)) throw new Error('Unreadable journal row');
          result.push(record);
        } while (cursor.goToNextRow());
      }
      if (count !== result.length) throw new Error('Incomplete journal read');
    } finally {
      cursor.close();
    }
    return result;
  }

  async put(record: MoodRecord): Promise<void> {
    if (this.db === null) throw new Error('Journal not initialized');
    await this.db.executeSql('INSERT OR REPLACE INTO journal(id, stamp, payload) VALUES(?, ?, ?)',
      [record.id, record.timestamp, JSON.stringify(record)]);
  }

  async remove(id: string): Promise<void> {
    if (this.db === null) throw new Error('Journal not initialized');
    await this.db.executeSql('DELETE FROM journal WHERE id = ?', [id]);
  }
}
