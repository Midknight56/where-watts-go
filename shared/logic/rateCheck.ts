import domain from '../schemas/domain_enums.json';
import { exactQuote } from './labelCheck';

interface RateCard { topic: string; quote: string }
const topics = new Set(domain.$defs.card_topic.enum);

export function checkRateCards(schedule: string, cards: readonly RateCard[]) {
  return cards.filter(card => topics.has(card.topic) && exactQuote(schedule, card.quote))
    .map(({ topic, quote }) => ({ topic, quote }));
}

export function cloudRateBody(input: { schedule: string }) {
  return { schedule: input.schedule };
}
