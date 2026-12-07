/**
 * Money is always an integer number of paise (₹1 = 100 paise), never a float.
 * Database columns use bigint `*_paise`; in TypeScript a safe integer `number`
 * is enough (Number.MAX_SAFE_INTEGER paise ≈ ₹90 trillion).
 */
declare const paiseBrand: unique symbol;
export type Paise = number & { readonly [paiseBrand]: true };

export function paise(value: number): Paise {
  if (!Number.isSafeInteger(value)) {
    throw new RangeError(`Paise must be a safe integer, got ${value}`);
  }
  return value as Paise;
}

/** Parses a rupee amount typed by a person ("1,250.50", "₹800") into paise. */
export function rupeesToPaise(input: string | number): Paise {
  const text = typeof input === 'number' ? input.toFixed(2) : input.replace(/[₹,\s]/g, '');
  const match = /^(-)?(\d+)(?:\.(\d{1,2}))?$/.exec(text);
  if (!match) throw new RangeError(`Not a rupee amount: ${String(input)}`);
  const [, sign, whole, fraction = ''] = match;
  const value = Number(whole) * 100 + Number(fraction.padEnd(2, '0'));
  return paise(sign ? -value : value);
}

const inr = new Intl.NumberFormat('en-IN', {
  style: 'currency',
  currency: 'INR',
  minimumFractionDigits: 0,
  maximumFractionDigits: 2,
});

/** Formats paise for display, Indian grouping: 125000000 → "₹12,50,000". */
export function formatINR(amount: Paise | number): string {
  return inr.format(amount / 100);
}

/** basis points: 800 bps = 8%. Rounds half up to the nearest paisa. */
export function applyBps(amount: Paise, bps: number): Paise {
  if (!Number.isInteger(bps)) throw new RangeError('bps must be an integer');
  return paise(Math.round((amount * bps) / 10_000));
}
