import { useState } from 'react';
import clsx from 'clsx';
import { RiskTier } from '@vault-strategy/contracts';
import { factory } from '@/lib/contracts';
import { TIERS } from '@/lib/strategy';
import { useTx } from '@/hooks/useTx';
import { Spinner } from './ui/Spinner';

export function CreateVault({ compact = false }: { compact?: boolean }) {
  const [risk, setRisk] = useState<RiskTier>(RiskTier.Medium);
  const { run, isPending } = useTx();

  const create = () =>
    run([{ label: 'Create vault', request: { ...factory, functionName: 'createVault', args: [risk] } }], `${TIERS[risk].name}-risk vault created.`);

  return (
    <section className="panel p-5 sm:p-6" aria-labelledby="create-title">
      <h2 id="create-title" className="text-lg font-bold">
        {compact ? 'Open another vault' : 'Open your first vault'}
      </h2>
      <p className="mt-1 text-sm text-steel">
        Each vault is its own contract owned by your wallet. The risk tier caps how far rebalances can lever it.
      </p>

      <fieldset className="mt-4">
        <legend className="sr-only">Risk tier</legend>
        <div className="grid gap-2 sm:grid-cols-3 lg:grid-cols-1 xl:grid-cols-3">
          {Object.values(TIERS).map((t) => (
            <label
              key={t.tier}
              className={clsx(
                'flex min-h-11 cursor-pointer items-center gap-3 rounded-(--radius-control) border px-3 py-2.5 transition-colors has-focus-visible:outline-3 has-focus-visible:outline-offset-2 has-focus-visible:outline-ink',
                risk === t.tier ? 'border-ink bg-btc-soft' : 'border-line-strong hover:border-ink',
              )}
            >
              <input
                type="radio"
                name="risk"
                className="sr-only"
                value={t.tier}
                checked={risk === t.tier}
                onChange={() => setRisk(t.tier)}
              />
              <span
                aria-hidden
                className={clsx('grid size-5 shrink-0 place-items-center rounded-full border-2', risk === t.tier ? 'border-ink' : 'border-line-strong')}
              >
                {risk === t.tier && <span className="size-2.5 rounded-full bg-ink" />}
              </span>
              <span>
                <span className="block font-semibold">{t.name}</span>
                <span className="block text-xs text-steel">{t.summary}</span>
              </span>
            </label>
          ))}
        </div>
      </fieldset>

      <button type="button" className="btn btn-primary mt-4 w-full" onClick={create} disabled={isPending}>
        {isPending ? <Spinner /> : null}
        {isPending ? 'Creating vault…' : `Create ${TIERS[risk].name.toLowerCase()}-risk vault`}
      </button>
    </section>
  );
}
