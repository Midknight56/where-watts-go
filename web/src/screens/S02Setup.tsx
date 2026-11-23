import { useState } from 'preact/hooks';
import { app } from '../app/core';
import { act } from '../app/act';
import { go } from '../app/route';
import { WorkspaceExistsError } from '../data/repo';
import { Button, Field, t } from '../ui/parts';
import { nameHint } from '../app/strings';
import currencies from '@shared/tables/currencies.json';

export function Setup() {
  const [name, setName] = useState('');
  const [currency, setCurrency] = useState(currencies.listed[0]);
  const [busy, setBusy] = useState(false);

  async function start(next: string) {
    if (busy || !name.trim()) return;
    setBusy(true);
    try {
      const saved = await act('workspace_create', {}, async () => {
        try {
          await app.repo.createWorkspace({ name, currency });
          return true;
        } catch (error) {
          if (!(error instanceof WorkspaceExistsError)) throw error;
          await app.repo.load();
          return false;
        }
      }, (created) => created ? 'success' : 'blocked');
      if (saved !== undefined) {
        if (saved) app.telemetry.log('workspace_create');
        go(saved ? next : 'home', true);
      }
    } finally {
      setBusy(false);
    }
  }

  return (
    <section data-screen="S2" class="stack">
      <h1 class="title">{t('setup.title')}</h1>
      <form class="stack" onSubmit={(e) => { e.preventDefault(); void start('home'); }}>
        <Field id="workspace-name" label={t('setup.name')}>
          <input id="workspace-name" class="input" value={name} placeholder={nameHint()} maxLength={60} required onInput={(e) => setName(e.currentTarget.value)} />
        </Field>
        <Field id="currency" label={t('setup_money')}>
          <select id="currency" class="input" value={currency} onChange={e => setCurrency(e.currentTarget.value)}>
            {currencies.listed.map(code => <option key={code}>{code}</option>)}
          </select>
        </Field>
        <button type="submit" class="btn main" disabled={busy || !name.trim()}>{t('common.start')}</button>
        <div class="row-btns">
          <Button disabled={busy || !name.trim()} onClick={() => void start('add-thing')}>{t('add_thing')}</Button>
          <Button disabled={busy || !name.trim()} onClick={() => void start('bills')}>{t('add_bill')}</Button>
        </div>
      </form>
    </section>
  );
}
