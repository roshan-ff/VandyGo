import { describe, expect, it } from 'vitest';
import { formatIST, fromIST, istDate, istStartOfDay } from './time';

describe('IST time helpers', () => {
  it('maps late-evening UTC to the next IST day', () => {
    expect(istDate(new Date('2027-01-14T18:29:59Z'))).toBe('2027-01-14');
    expect(istDate(new Date('2027-01-14T18:30:00Z'))).toBe('2027-01-15');
  });

  it('computes the start of an IST day', () => {
    expect(istStartOfDay('2027-01-15').toISOString()).toBe('2027-01-14T18:30:00.000Z');
  });

  it('round-trips wall-clock IST', () => {
    const instant = fromIST('2027-01-15', '10:30');
    expect(instant.toISOString()).toBe('2027-01-15T05:00:00.000Z');
    expect(formatIST(instant)).toContain('10:30');
  });
});
