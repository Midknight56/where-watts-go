import { describe, expect, it } from 'vitest';
import fixture from '../fixtures/logic/card_ids.json';
import { cardId } from './cardId';

describe('shared rate card ids', () => {
  it('matches every cross platform golden', () => {
    for (const row of fixture.cases) {
      expect(cardId(row.source, row.topic, row.quote)).toBe(row.id);
    }
  });
});