/**
 * Business time zone helpers. Storage is always UTC (timestamptz); anything a
 * person sees or that depends on "the day" (daily rates, opening hours) uses IST.
 * India has no DST, so Asia/Kolkata is a fixed UTC+05:30.
 */
export const BUSINESS_TIMEZONE = 'Asia/Kolkata';
const IST_OFFSET_MS = (5 * 60 + 30) * 60 * 1000;

/** The IST calendar date (YYYY-MM-DD) of an instant. */
export function istDate(instant: Date): string {
  return new Date(instant.getTime() + IST_OFFSET_MS).toISOString().slice(0, 10);
}

/** The instant at which the given IST calendar date starts (00:00 IST). */
export function istStartOfDay(date: string): Date {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) throw new RangeError(`Not a date: ${date}`);
  return new Date(Date.parse(`${date}T00:00:00.000Z`) - IST_OFFSET_MS);
}

/** Interprets a wall-clock IST date and time ("2027-01-15", "10:30") as an instant. */
export function fromIST(date: string, time: string): Date {
  if (!/^\d{2}:\d{2}$/.test(time)) throw new RangeError(`Not a time: ${time}`);
  return new Date(Date.parse(`${date}T${time}:00.000Z`) - IST_OFFSET_MS);
}

const display = new Intl.DateTimeFormat('en-IN', {
  timeZone: BUSINESS_TIMEZONE,
  day: 'numeric',
  month: 'short',
  hour: '2-digit',
  minute: '2-digit',
  hour12: false,
});

/** "15 Jan, 10:30" in IST. */
export function formatIST(instant: Date): string {
  return display.format(instant);
}
