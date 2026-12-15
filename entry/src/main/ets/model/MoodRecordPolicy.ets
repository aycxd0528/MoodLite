import { MoodRecord, formatDateStr, generateUUID } from './MoodRecord';

interface RawMoodRecord {
  id?: Object;
  timestamp?: Object;
  dateStr?: Object;
  score?: Object;
  text?: Object;
  images?: Object;
  location?: Object;
  tags?: Object;
  daily?: Object;
  feelings?: Object;
}

function isValidDateStr(dateStr: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dateStr)) return false;
  const parts: string[] = dateStr.split('-');
  const year: number = Number(parts[0]);
  const month: number = Number(parts[1]);
  const day: number = Number(parts[2]);
  const date = new Date(year, month - 1, day);
  return date.getFullYear() === year &&
    date.getMonth() === month - 1 &&
    date.getDate() === day;
}

function normalizedScore(value: Object | undefined): number | null {
  let score: number;
  if (typeof value === 'number') {
    score = value;
  } else if (typeof value === 'string' && value.trim().length > 0) {
    score = Number(value);
  } else {
    return null;
  }
  if (!Number.isFinite(score)) return null;
  return Math.max(-2, Math.min(2, Math.round(score)));
}

function stringArray(value: Object | undefined): string[] {
  if (!Array.isArray(value)) return [];
  const result: string[] = [];
  for (const item of value as Object[]) {
    if (typeof item === 'string') result.push(item);
  }
  return result;
}

export function normalizeMoodRecord(value: Object | null | undefined): MoodRecord | null {
  if (value === null || typeof value !== 'object' || Array.isArray(value)) return null;
  const raw = value as RawMoodRecord;
  if (typeof raw.id !== 'string' || raw.id.trim().length === 0) return null;
  if (typeof raw.timestamp !== 'number' || !Number.isFinite(raw.timestamp) || raw.timestamp <= 0) return null;
  if (typeof raw.dateStr !== 'string' || !isValidDateStr(raw.dateStr)) return null;
  const score: number | null = normalizedScore(raw.score);
  if (score === null) return null;

  const record: MoodRecord = {
    id: raw.id,
    timestamp: raw.timestamp,
    dateStr: raw.dateStr,
    score: score,
    text: typeof raw.text === 'string' ? raw.text : '',
    images: stringArray(raw.images),
    location: typeof raw.location === 'string' ? raw.location : '',
    tags: stringArray(raw.tags),
  };
  if (raw.daily === true) record.daily = true;
  const words = stringArray(raw.feelings);
  if (words.length > 0) record.feelings = words;
  return record;
}

export function parseMoodRecords(raw: string): MoodRecord[] {
  try {
    const parsed: Object = JSON.parse(raw) as Object;
    if (!Array.isArray(parsed)) return [];
    const records: MoodRecord[] = [];
    for (const value of parsed as Object[]) {
      const record: MoodRecord | null = normalizeMoodRecord(value);
      if (record !== null) records.push(record);
    }
    records.sort((a: MoodRecord, b: MoodRecord): number => b.timestamp - a.timestamp);
    return records;
  } catch (_err) {
    return [];
  }
}

export function buildEditedMoodRecord(
  original: MoodRecord,
  score: number,
  text: string,
  tags: string[],
): MoodRecord {
  const nextScore: number = Number.isFinite(score)
    ? Math.max(-2, Math.min(2, Math.round(score)))
    : original.score;
  const edited: MoodRecord = {
    id: original.id,
    timestamp: original.timestamp,
    dateStr: original.dateStr,
    score: nextScore,
    text: text,
    images: [...original.images],
    location: original.location,
    tags: [...tags],
  };
  if (original.daily === true) edited.daily = true;
  if (original.feelings) edited.feelings = [...original.feelings];
  return edited;
}

/** A score is an explicit choice. A neutral score (0) is not the absence of input. */
export function createMoodEntry(score: number, text: string, tags: string[],
  timestamp: number = Date.now()): MoodRecord | null {
  if (!Number.isInteger(score) || score < -2 || score > 2 ||
    !Number.isFinite(timestamp) || timestamp <= 0 || !Number.isFinite(new Date(timestamp).getTime())) return null;
  return {
    id: generateUUID(), timestamp: timestamp, dateStr: formatDateStr(new Date(timestamp)),
    score: score, text: text, images: [], location: '', tags: [...tags],
  };
}

/** No second tap while I/O is pending. A failed write can be retried immediately. */
export class TapGuard {
  private busy: boolean = false;
  private savedAt: number = 0;

  begin(now: number): boolean {
    const elapsed: number = now - this.savedAt;
    if (this.busy || (this.savedAt > 0 && elapsed >= 0 && elapsed < 550)) return false;
    this.busy = true;
    return true;
  }

  end(success: boolean, now: number): void {
    this.busy = false;
    this.savedAt = success ? now : 0;
  }
}

/** Migration is stricter than the tolerant V1 list renderer. Never import partial data. */
export function readLegacyJournal(raw: string): MoodRecord[] {
  const items: Object = JSON.parse(raw) as Object;
  if (!Array.isArray(items)) throw new Error('Unsupported journal format');
  const records: MoodRecord[] = [];
  const ids: Set<string> = new Set<string>();
  for (const item of items as Object[]) {
    const record: MoodRecord = checkedJournalRow(item);
    if (ids.has(record.id)) throw new Error('Duplicate journal entry');
    ids.add(record.id);
    records.push(record);
  }
  return records;
}

/** Validate all persisted fields, rather than silently coercing malformed notes or tags. */
export function checkedJournalRow(item: Object): MoodRecord {
  const record: MoodRecord | null = normalizeMoodRecord(item);
  if (record === null || !Number.isSafeInteger(record.timestamp) ||
    !Number.isFinite(new Date(record.timestamp).getTime())) throw new Error('Invalid journal entry');
  const original: RawMoodRecord = item as RawMoodRecord;
  if (original.daily !== undefined && original.daily !== true) throw new Error('Invalid journal kind');
  if (original.feelings !== undefined) {
    const words = record.feelings;
    if (!words || JSON.stringify(original.feelings) !== JSON.stringify(words) ||
      words.some((word: string) => !word.trim()) || new Set<string>(words).size !== words.length) {
      throw new Error('Invalid feeling words');
    }
  }
  if ((original.text !== undefined && original.text !== record.text) ||
    (original.location !== undefined && original.location !== record.location) ||
    (original.tags !== undefined && JSON.stringify(original.tags) !== JSON.stringify(record.tags)) ||
    (original.images !== undefined && JSON.stringify(original.images) !== JSON.stringify(record.images)) ||
    Number(original.score) !== record.score) throw new Error('Lossy journal conversion');
  return record;
}
