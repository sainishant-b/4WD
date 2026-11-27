/** 83456 -> "1:23.46". Same m:ss.cc shape as Game.format_time in scripts/game_data.gd. */
export function formatTime(timeMs: number): string {
  const centis = Math.round(timeMs / 10);
  const minutes = Math.floor(centis / 6000);
  const seconds = Math.floor((centis % 6000) / 100);
  const rest = centis % 100;
  return `${minutes}:${String(seconds).padStart(2, '0')}.${String(rest).padStart(2, '0')}`;
}
