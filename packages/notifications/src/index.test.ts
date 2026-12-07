import { describe, expect, it, vi } from 'vitest';
import { consoleSmsSender, maskPhone } from './index';

describe('notifications', () => {
  it('masks phone numbers', () => {
    expect(maskPhone('+919876543210')).toBe('*********3210');
  });

  it('console SMS adapter never logs the full number', async () => {
    const log = vi.fn();
    await consoleSmsSender(log).send({
      to: '+919876543210',
      templateId: 't1',
      variables: { otp: '123456' },
    });
    expect(JSON.stringify(log.mock.calls)).not.toContain('9876543210');
  });
});
