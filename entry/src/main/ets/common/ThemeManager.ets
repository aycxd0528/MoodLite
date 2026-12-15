import { ColorTokens, Ink, Paper } from './styles';

/** V1 accent preferences intentionally do not affect V2 surfaces. */
export function resolveColors(darkMode: boolean): ColorTokens {
  return darkMode ? Ink : Paper;
}

// Filter SVG strokes rather than inverting the surrounding ArkUI layer.
// The last row preserves alpha, including transparent corners and antialiasing.
const SOURCE_INK: ColorFilter = new ColorFilter([
  1, 0, 0, 0, 0,
  0, 1, 0, 0, 0,
  0, 0, 1, 0, 0,
  0, 0, 0, 1, 0,
]);
const LIGHT_INK: ColorFilter = new ColorFilter([
  -1, 0, 0, 0, 255,
  0, -1, 0, 0, 255,
  0, 0, -1, 0, 255,
  0, 0, 0, 1, 0,
]);

export function symbolFilter(light: boolean): ColorFilter {
  return light ? LIGHT_INK : SOURCE_INK;
}
