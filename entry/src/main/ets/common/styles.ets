/** Ink and paper: each foreground has a matching light and dark surface. */
export interface ColorTokens {
  BG: string; CARD: string; SELECTED_BG: string; ACCENT_TEXT: string; ACTION_BG: string;
  TEXT_MAIN: string; TEXT_GRAY: string; BTN_TEXT: string; SHADOW_COLOR: string;
  DIVIDER: string; DELETE_TEXT: string; DANGER_BG: string; TEXT_HINT: string;
  // Only foregrounds and data marks use color. Sheets and controls remain neutral.
  MOOD_LOW: string; MOOD_CALM: string; MOOD_MIXED: string; DANGER_FG: string;
  BAR_TRACK: string; SUBTLE_INK: string;
}

export const Paper: ColorTokens = {
  BG: '#F5F5F5', CARD: '#FFFFFF', SELECTED_BG: '#EAEAEA',
  ACCENT_TEXT: '#00654C', ACTION_BG: '#171717', TEXT_MAIN: '#151515',
  TEXT_GRAY: '#606060', TEXT_HINT: '#626262', BTN_TEXT: '#FFFFFF',
  DIVIDER: '#E3E3E3', DELETE_TEXT: '#AA2A25', DANGER_BG: '#171717',
  DANGER_FG: '#FFA898',
  MOOD_LOW: '#71458B', MOOD_CALM: '#526334', MOOD_MIXED: '#8B5113',
  BAR_TRACK: '#EDEDED', SUBTLE_INK: '#555555',
  SHADOW_COLOR: 'rgba(0,0,0,0.045)',
};

export const Ink: ColorTokens = {
  BG: '#0D0D0D', CARD: '#1D1D1D', SELECTED_BG: '#353535',
  ACCENT_TEXT: '#83DFBC', ACTION_BG: '#F5F5F5', TEXT_MAIN: '#F8F8F8',
  TEXT_GRAY: '#B9B9B9', TEXT_HINT: '#BEBEBE', BTN_TEXT: '#151515',
  DIVIDER: '#363636', DELETE_TEXT: '#FFA898', DANGER_BG: '#F5F5F5',
  DANGER_FG: '#AA2A25',
  MOOD_LOW: '#D7B8F7', MOOD_CALM: '#BED395', MOOD_MIXED: '#FFBF68',
  BAR_TRACK: '#383838', SUBTLE_INK: '#CECECE',
  SHADOW_COLOR: 'rgba(0,0,0,0.15)',
};

export interface ShadowDef { radius: number; color: string; offsetY: number; }
export interface ShadowTokens { CARD: ShadowDef; PLUS: ShadowDef; }
export interface RadiusTokens { CARD: number; BUTTON: number; SMALL: number; TINY: number; FULL: number; }
export interface SpacingTokens { XS: number; SM: number; MD: number; LG: number; XL: number; BOTTOM_BREATH: number; HEADER_TOP: number; }
export interface FontTokens { TITLE: number; SUBTITLE: number; BODY: number; CAPTION: number; SMALL: number; TINY: number; }
export interface LayoutTokens { TAB_BAR_H: number; CARD_PAD: number; CENTER_BTN: number; }
export interface MoodTokens { MIN: number; MAX: number; LABELS: string[]; }

export const Shadow: ShadowTokens = {
  CARD: { radius: 12, color: Paper.SHADOW_COLOR, offsetY: 3 },
  PLUS: { radius: 6, color: Paper.SHADOW_COLOR, offsetY: 2 },
};
export const R: RadiusTokens = { CARD: 22, BUTTON: 24, SMALL: 12, TINY: 8, FULL: 30 };
export const S: SpacingTokens = { XS: 8, SM: 12, MD: 16, LG: 22, XL: 32, BOTTOM_BREATH: 36, HEADER_TOP: 28 };
export const F: FontTokens = { TITLE: 30, SUBTITLE: 22, BODY: 17, CAPTION: 14, SMALL: 13, TINY: 12 };
export const L: LayoutTokens = { TAB_BAR_H: 68, CARD_PAD: 18, CENTER_BTN: 48 };
export const Mood: MoodTokens = {
  MIN: -2, MAX: 2,
  LABELS: ['很糟糕', '不太好', '平静', '不错', '很棒'],
};
