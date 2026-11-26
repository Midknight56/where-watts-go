import { expect, it, vi } from 'vitest';
import type { Router } from '@kit';
import { readHours } from '../../../src/logic/requests';

const names = ['Fridge', 'TV', 'A/C', 'Fan', 'Light'];
const tv = (hours_per_day: number, thing_name = 'TV') => ({ thing_name, hours_per_day });
const read = (line: string, items: ReturnType<typeof tv>[], source = 'device') =>
  readHours({ runChecked: vi.fn().mockResolvedValue({ ok: true, source, value: { items } }) } as unknown as Router,
    line, names, {});

it.each(['device', 'cloud'])('asks for TV hours after conflicting %s answers', async source => {
  expect(await read('tv 3 hours on weekdays and 8 on weekends', [tv(3), tv(8)], source))
    .toMatchObject({ matched: [], pick: [], unread: ['TV'] });
});

it('shows equal hours once and keeps other things', async () => {
  const fan = tv(2, 'Fan');
  expect(await read('tv 3 hours and fan 2 hours', [tv(3), fan, tv(3)]))
    .toMatchObject({ matched: [tv(3), fan], pick: [], unread: [] });
});

it('leaves conflicting hours blank even if another item can be read', async () => {
  const fan = tv(2, 'Fan');
  expect(await read('tv 3 hours on weekdays and 8 on weekends, fan 2 hours', [tv(3), fan, tv(8, 'tv')]))
    .toMatchObject({ matched: [fan], pick: [], unread: ['TV'] });
});
