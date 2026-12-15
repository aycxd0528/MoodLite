import { ColorTokens, Ink, Paper } from './styles';

/** V1 accent preferences intentionally do not affect V2 surfaces. */
export function resolveColors(darkMode: boolean): ColorTokens {
  return darkMode ? Ink : Paper;
}
