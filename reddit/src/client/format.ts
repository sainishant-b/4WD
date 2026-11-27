// The time format is shared with the server (its comment text); see shared/format.ts.
export { formatTime } from '../shared/format.ts';

/** "2026-11-27" -> "Nov 27". */
export function formatDate(isoDate: string): string {
  return new Date(`${isoDate}T00:00:00Z`).toLocaleDateString('en-US', {
    month: 'short',
    day: 'numeric',
    timeZone: 'UTC',
  });
}
