// Gap 4 acceptance test: every registered model feature can be named in the feature field of the shell's events.
// A spent cloud quota on f7_cuts logs wait_cloud_shown: a strict (debug and test) build must not throw, and a
// release build must keep the event, not drop it.
import { describe, it, expect } from 'vitest';
import { createTelemetry } from '../../kit/telemetry';
import { eventTable } from '../../src/app/telemetry';
import { features } from '../../src/ai/features';

const withFeature = Object.entries(eventTable).filter(([, spec]) => spec && 'feature' in spec).map(([name]) => name);

describe('feature events name every registered feature', () => {
  it('the shell events with a feature field are found', () => {
    expect(withFeature).toEqual(expect.arrayContaining(['wait_cloud_shown', 'consent_start', 'consent_end']));
  });

  it('a spent cloud quota on f7_cuts logs wait_cloud_shown in a strict build without a throw', () => {
    const sent: string[] = [];
    const t = createTelemetry({ events: eventTable, featureIds: () => features.map((f) => f.id), sink: (n) => sent.push(n), strict: true });
    expect(() => t.log('wait_cloud_shown', { feature: 'f7_cuts' })).not.toThrow();
    expect(sent).toEqual(['wait_cloud_shown']);
  });

  it('a release build keeps wait_cloud_shown for f7_cuts, not dropped', () => {
    const sent: string[] = [];
    const t = createTelemetry({ events: eventTable, featureIds: () => features.map((f) => f.id), sink: (n) => sent.push(n), strict: false });
    expect(t.log('wait_cloud_shown', { feature: 'f7_cuts' })).toBe(true);
    expect(sent).toEqual(['wait_cloud_shown']);
    expect(t.refused()).toBe(0);
  });

  it('every event with a feature field accepts every registered feature id', () => {
    const refused: string[] = [];
    const t = createTelemetry({ events: eventTable, featureIds: () => features.map((f) => f.id), sink: () => {}, strict: false });
    for (const name of withFeature) for (const { id } of features) if (!t.log(name, { feature: id })) refused.push(`${name}.feature ${id}`);
    expect(refused).toEqual([]);
  });
});
