// Hash routes. Each screen and sheet has its own route, so the layout gate and tests can open it directly.
import { useEffect, useState } from 'preact/hooks';
import { app, useApp } from './core';

export interface Route { name: string; id?: string; q: URLSearchParams }

export function parse(hash: string): Route {
  const [path, query = ''] = hash.replace(/^#\/?/, '').split('?');
  const [name = '', id] = (path ?? '').split('/');
  return { name: name || 'home', id, q: new URLSearchParams(query) };
}

export function go(path: string, replace = false) {
  const h = `#/${path.replace(/^#?\/?/, '')}`;
  if (replace) history.replaceState(null, '', h);
  else location.hash = h;
  if (replace) window.dispatchEvent(new HashChangeEvent('hashchange'));
}

/** Back returns to a named screen, so it always lands on the tab root it came from (3b). */
export const back = (to: string) => go(to);

export function useRoute(): Route {
  const [r, setR] = useState(parse(location.hash));
  useEffect(() => {
    const on = () => { setR(parse(location.hash)); window.scrollTo(0, 0); };
    window.addEventListener('hashchange', on);
    return () => window.removeEventListener('hashchange', on);
  }, []);
  return r;
}

/** The tab root a route belongs to. */
export const wattsRoutes = ['add-thing', 'thing', 'hours', 'bills', 'split', 'cut-list', 'meter', 'bill-check', 'note', 'rates'];

// Four tabs on every platform (redesign of 24 Nov 2026, as the iPhone build): Home, Bills, Meter, More.
export function tabOf(name: string): 'home' | 'bills' | 'meter' | 'more' {
  if (name === 'bills' || name === 'bill-check') return 'bills';
  if (name === 'meter') return 'meter';
  return (name === 'home' || wattsRoutes.includes(name)) ? 'home' : 'more';
}

export function routeFor(o: { hasWorkspace: boolean; tourDone: boolean; route: string }): string | null {
  if (o.hasWorkspace) return o.route === 'tour' || o.route === 'setup' ? 'home' : null;
  if (['tour', 'setup', 'about'].includes(o.route)) return null;
  return o.tourDone ? 'setup' : 'tour';
}

export function useWatts() {
  const state = useApp();
  return { ...state, snap: app.repo.snap() };
}
