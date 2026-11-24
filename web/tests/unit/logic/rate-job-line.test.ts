import { describe, expect, it } from 'vitest';
import { rateJobLineKey } from '../../../src/logic/wording';
import { t } from '../../../src/app/strings';

// A rate schedule job that waits while there is signal is waiting for the cloud (a busy or slow model): the line says
// so, and "Waiting for a connection." is kept for no signal. Before, the line said only "Waiting" online on web and the
// no signal words on Android.
describe('rate job line', () => {
  it('says Waiting for the cloud while online and Waiting for a connection with no signal', () => {
    expect(t(rateJobLineKey('waiting', true))).toBe('Waiting for the cloud.');
    expect(t(rateJobLineKey('waiting_quota', true))).toBe('Waiting for the cloud.');
    expect(t(rateJobLineKey('waiting', false))).toBe('Waiting for a connection.');
    expect(t(rateJobLineKey('running', true))).toBe('Reading');
  });
});
