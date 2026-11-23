import { expect, it } from 'vitest';
import type { Job } from '@kit';
import { cardId } from '@shared/logic/cardId';
import { rateCardSide } from '../../../src/screens/S13Rates';

const job = (result: unknown) => ({
  id: 'rate-job', kind: 'f6_rates', feature: 'f6_rates', status: 'done', attempts: 1,
  modelIndex: 0, quotaHits: 0, nextTryAt: null, claimedBy: null, claimUntil: null,
  deviceId: 'device', payload: null, payloadRef: null, bytes: 0, lastError: null,
  result, createdAt: 1, updatedAt: 1,
} as unknown as Job);

it('shows the cloud source for each saved rate card id', () => {
  const cards = [
    cardId('Utility', 'energy_rate', '14 cents per kWh'),
    cardId('Utility', 'billing_period', 'Monthly billing'),
  ];
  const rows = [job({ count: cards.length, side: 'cloud', ids: cards })];

  expect(cards.map(id => rateCardSide(id, rows))).toEqual(['cloud', 'cloud']);
});

it('does not show a source for old results without ids', () => {
  const id = cardId('Utility', 'energy_rate', '14 cents per kWh');
  expect(rateCardSide(id, [job({ count: 1, side: 'cloud' })])).toBeUndefined();
});
