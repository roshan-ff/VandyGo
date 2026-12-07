import { describe, expect, it } from 'vitest';
import { applyBps, formatINR, paise, rupeesToPaise } from './money';

describe('money', () => {
  it('parses rupee strings into paise', () => {
    expect(rupeesToPaise('800')).toBe(80_000);
    expect(rupeesToPaise('₹1,250.5')).toBe(125_050);
    expect(rupeesToPaise('0.05')).toBe(5);
    expect(rupeesToPaise(99.99)).toBe(9_999);
  });

  it('rejects ambiguous amounts', () => {
    expect(() => rupeesToPaise('12.345')).toThrow(RangeError);
    expect(() => rupeesToPaise('abc')).toThrow(RangeError);
    expect(() => paise(1.5)).toThrow(RangeError);
  });

  it('formats with Indian digit grouping', () => {
    expect(formatINR(paise(125_000_000))).toBe('₹12,50,000');
    expect(formatINR(paise(80_050))).toBe('₹800.5');
  });

  it('applies basis points with half-up rounding (8% commission)', () => {
    expect(applyBps(paise(120_000), 800)).toBe(9_600);
    expect(applyBps(paise(1_006), 800)).toBe(80); // 80.48 → 80
    expect(applyBps(paise(1_007), 5_000)).toBe(504); // 503.5 → 504
  });
});
