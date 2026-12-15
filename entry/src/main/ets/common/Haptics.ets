import vibrator from '@ohos.vibrator';

let lastPulse: number = 0;

/** Only after a committed operation. Feedback is optional, never on the write path. */
function feedback(duration: number): void {
  try {
    if (AppStorage.get('hapticsEnabled') === false) return;
    const now = Date.now();
    const elapsed = now - lastPulse;
    // Coalesce an immediate undo or another control on the next page.
    if (lastPulse > 0 && elapsed >= 0 && elapsed < 160) return;
    lastPulse = now;
    const effect: vibrator.VibrateTime = { type: 'time', duration: duration };
    const attribute: vibrator.VibrateAttribute = { usage: 'touch' };
    vibrator.startVibration(effect, attribute).catch(() => {});
  } catch (_err) {
    // A missing motor or disabled system feedback cannot undo an accepted write.
  }
}

export function confirmWrite(): void { feedback(14); }
export function confirmUndo(): void { feedback(8); }
