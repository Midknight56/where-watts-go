import { describe, expect, it } from 'vitest';
import { rateJobLineKey } from '../../../src/logic/wording';
import { t } from '../../../src/app/strings';

describe('rate job line', () => {
  it('uses signal, sign-in and cloud words for waiting rate jobs', () => {
    expect(t(rateJobLineKey('waiting', true, true))).toBe('Waiting for the cloud.');
    expect(t(rateJobLineKey('waiting_quota', true, true))).toBe('Waiting for the cloud.');
    expect(t(rateJobLineKey('waiting', false, true))).toBe('Waiting for a connection.');
    expect(t(rateJobLineKey('waiting', true, false))).toBe('Still waiting for sign in.');
    expect(t(rateJobLineKey('running', true, false))).toBe('Reading');
  });
});
