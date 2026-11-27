import { useEffect } from 'preact/hooks';
import { app, canSync } from '../app/core';
import { go, useWatts, useRoute } from '../app/route';
import { Button, t } from '../ui/parts';
import { Icon, ListCard, ListRow, ScreenHead } from '../ui/frame';
import { AddThing } from './S04AddThing';
import { ThingScreen } from './S05Thing';
import { Hours } from './S06Hours';
import { Bills } from './S07Bills';
import { BillBreakdown, Split } from './S08Split';
import { CutList } from './S09CutList';
import { MeterLog } from './S10MeterLog';
import { BillCheckScreen } from './S11BillCheck';
import { Note } from './S12Note';
import { Rates } from './S13Rates';
import { resumeRates } from '../logic/requests';

export function Home() {
  const { snap, fake, online, account, consent, freshFetch } = useWatts();
  const route = useRoute();

  useEffect(() => {
    if ((import.meta.env.DEV || import.meta.env.MODE === 'e2e') && fake && snap.workspace &&
      new URLSearchParams(location.search).has('watts-demo')) void app.repo.seedWattsDemo().catch(() => undefined);
  }, [fake, snap.workspace?.id]);

  useEffect(() => {
    if (online && snap.workspace) void resumeRates().catch(() => undefined);
  }, [online, snap.workspace?.id, freshFetch, account, consent.cloud_help_on]);

  useEffect(() => {
    const repo = app.repo;
    const current = () => repo === app.repo && canSync();
    if (!fake && snap.workspace && current()) void repo.pullChildren(app.remote, current).catch(() => undefined);
  }, [fake, snap.workspace?.id, online, account, consent.sync_on, route.name]);

  // The shell sends all routes outside its own screen list to Home.
  switch (route.name) {
    case 'add-thing': return <AddThing />;
    case 'thing': return <ThingScreen key={route.id} id={route.id} />;
    case 'hours': return <Hours duty={route.q.get('mode') === 'duty'} />;
    case 'bills': return <Bills />;
    case 'split': return <Split id={route.id} />;
    case 'cut-list': return <CutList />;
    case 'meter': return <MeterLog />;
    case 'bill-check': return <BillCheckScreen id={route.id} />;
    case 'note': return <Note key={route.id} id={route.id} />;
    case 'rates': return <Rates />;
  }

  return (
    <section data-screen="S3" class="stack">
      <ScreenHead title={t('home_title')} />
      {!snap.things.length && !snap.bills.length && <p>{t('home.empty')}</p>}
      <BillBreakdown bill={snap.bills[0] ?? null} links />
      <div class="row-btns">
        <Button kind="main" onClick={() => go('add-thing')}><Icon name="add" />{t('add_thing')}</Button>
        <Button onClick={() => go('bills')}>{t('add_bill')}</Button>
      </div>
      <ListCard>
        <ListRow name={t('hours_title')} lead="schedule" onClick={() => go('hours')} />
        {!!snap.bills.length && <ListRow name={t('split_action')} lead="call_split" onClick={() => go('split')} />}
        <ListRow name={t('cut_list_title')} lead="content_cut" onClick={() => go('cut-list')} />
      </ListCard>
    </section>
  );
}
