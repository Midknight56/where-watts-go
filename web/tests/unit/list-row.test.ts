// A list row that can be pressed can also be off, for example while a save runs.
import { expect, it } from 'vitest';
import { ListRow } from '../../src/ui/frame';

type Node = { type: unknown; props: Record<string, unknown> & { children?: unknown } };

it('an off row is a disabled button', () => {
  const item = ListRow({ name: 'Export', onClick: () => {}, disabled: true } as Parameters<typeof ListRow>[0]) as unknown as Node;
  const button = item.props.children as Node;
  expect(button.type).toBe('button');
  expect(button.props.disabled).toBe(true);
});
