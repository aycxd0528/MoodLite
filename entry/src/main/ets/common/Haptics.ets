import vibrator from '@ohos.vibrator';

export function confirmWrite(): void {
  if (AppStorage.get('hapticsEnabled') === false) return;
  const effect: vibrator.VibrateTime = { type: 'time', duration: 15 };
  const attribute: vibrator.VibrateAttribute = { usage: 'touch' };
  try {
    vibrator.startVibration(effect, attribute).catch(() => {});
  } catch (_err) {
    // No vibration motor / permission: the visible receipt still works.
  }
}
