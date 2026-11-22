// The shell (3b): top bar with the mark, signal chip and sync chip; the tab bar or left rail; the screen; and the
// sheets that can open over any screen (What goes up, conflicts, the toast, the storage error).
import { useEffect, useState } from 'preact/hooks';
import { useApp, set, app } from './core';
import { useRoute, go, tabOf, routeFor, type Route } from './route';
import { t, Button, Toast, Sheet, Waterline } from '../ui/parts';
import { useMedia } from '../ui/theme';
import { useBarHeight, useLoose } from '../ui/fit';
import appInfo from '@shared/tables/app.json';
import { Tour } from '../screens/S01Tour';
import { Setup } from '../screens/S02Setup';
import { Home } from '../screens/S03Home';
import { More } from '../screens/S19More';
import { ModelScreen } from '../screens/S20Model';
import { WhatGoesUp, UpLog } from '../screens/S21Up';
import { Ledger } from '../screens/S22Ledger';
import { About } from '../screens/S23About';
import { Conflicts } from '../screens/Conflicts';

function useNarrow() {
  return useMedia('narrow');
}

function TopBar() {
  const s = useApp();
  const narrow = useNarrow();
  const top = useLoose<HTMLElement>(1 / 5);
  const [status, setStatus] = useState(false);
  const signal = s.online ? <span class="chip plain" data-chip="signal">{t('chip.online')}</span> : <span class="chip wait" data-chip="signal">{t('chip.offline')}</span>;
  const syncWord = !s.consent.sync_on || s.account === 'none' ? (s.waiting > 0 && s.consent.sync_on ? t('chip.waiting', { n: s.waiting }) : t('chip.saved_here'))
    : s.waiting > 0 ? t('chip.waiting', { n: s.waiting }) : t('chip.synced');
  return (
    <header class="topbar" ref={top}>
      <div class="mark" aria-label={appInfo.app_name}>
        <span class="mark-row"><img class="app-icon" src="/icon.svg" alt="" /> {narrow ? '' : appInfo.app_name}</span>
        <Waterline />
      </div>
      {narrow ? (
        <button class="chip plain" onClick={() => setStatus(true)} aria-label={t('chip.status')} data-chip="status"> {t('chip.status_line', { signal: t(s.online ? 'chip.online' : 'chip.offline'), sync: syncWord })}</button>
      ) : (
        <>
          {signal}
          <button class="chip plain" data-chip="sync" onClick={() => go('ledger')}>{syncWord}</button>
        </>
      )}
      {status && (
        <Sheet title={t('chip.status')} onClose={() => setStatus(false)}>
          <div class="row-btns">{signal}</div>
          <Button onClick={() => { setStatus(false); go('ledger'); }}>{syncWord}</Button>
        </Sheet>
      )}
    </header>
  );
}

const TABS: Array<['home' | 'more', string]> = [['home', 'tab.home'], ['more', 'tab.more']];

function TabBar({ current }: { current: string }) {
  const bar = useBarHeight<HTMLElement>('--tab-h');
  return (
    <nav class="tabbar" ref={bar} aria-label={t('nav.tabs')}>
      {TABS.map(([k, label]) => (
        <button key={k} class="tab" aria-current={current === k ? 'page' : undefined} onClick={() => go(k)}>{t(label)}</button>
      ))}
    </nav>
  );
}

function ModelBar() {
  const s = useApp();
  if (s.gate.kind !== 'downloading') return null;
  return <div class="dlbar" role="status">{t('gate.bar', { pct: Math.round(s.gate.progress * 100) })}</div>;
}

const FULL = new Set(['tour', 'setup']);

function Screen({ r }: { r: Route }) {
  switch (r.name) {
    case 'tour': return <Tour />;
    case 'setup': return <Setup />;
    case 'home': return <Home />;
    case 'more': return <More sheet={r.q.get('sheet')} />;
    case 'model': return <ModelScreen />;
    case 'up': return <UpLog />;
    case 'ledger': return <Ledger />;
    case 'about': return <About />;
    case 'conflicts': return <Conflicts />;
    default: return <Home />;
  }
}

export function App() {
  const s = useApp();
  const r = useRoute();
  useEffect(() => {
    const to = routeFor({ hasWorkspace: !!s.snap.workspace, tourDone: s.prefs.tour_done, route: r.name });
    if (to) go(to, true);
  }, [s.snap.workspace, s.prefs.tour_done, r.name]);
  const full = FULL.has(r.name);
  return (
    <div class="shell">
      {!full && <TabBar current={tabOf(r.name)} />}
      <div class="main">
        <TopBar />
        <ModelBar />
        {s.storageError && <div class="dlbar err" role="alert">{t('common.storage_full')}</div>}
        <main class={full ? "content full-content" : "content"}>
          <Screen r={r} />
        </main>
      </div>
      {s.ask && <WhatGoesUp req={s.ask} />}
      {r.name !== 'conflicts' && s.conflicts.some((c) => c.change.state === 'conflict') && <Conflicts />}
      {s.toast && <Toast text={s.toast.text} action={s.toast.action} onAction={s.toast.onAction} onDone={() => set({ toast: null })} />}
    </div>
  );
}

export { app };
