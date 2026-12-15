import window from '@ohos.window';
import { resolveColors } from './ThemeManager';

export function systemBarProperties(darkMode: boolean): window.SystemBarProperties {
  const contentColor: string = darkMode ? '#FFFFFF' : '#181818';
  const background: string = resolveColors(darkMode).BG;
  return {
    statusBarColor: background,
    navigationBarColor: background,
    statusBarContentColor: contentColor,
    navigationBarContentColor: contentColor,
    enableStatusBarAnimation: true,
  };
}

export function syncSystemBars(context: Context | undefined, darkMode: boolean): void {
  if (!context) return;
  window.getLastWindow(context).then((mainWindow: window.Window) => {
    mainWindow.setWindowSystemBarProperties(systemBarProperties(darkMode)).catch((err: Error) => {
      console.error('[MoodLite] System bar update failed: ' + JSON.stringify(err));
    });
  }).catch((err: Error) => {
    console.error('[MoodLite] Main window unavailable for system bar update: ' + JSON.stringify(err));
  });
}
