import { ExternalLink } from 'lucide-react';
import type { Vault } from '@/hooks/useVaults';
import { explorerAddressUrl } from '@/lib/chain';
import { formatBtc, formatUsd, shortAddress } from '@/lib/format';
import { formatHealth, netValueBtc, tierInfo } from '@/lib/strategy';
import { LeverageMeter } from './LeverageMeter';

export function VaultCard({ vault, price, onManage }: { vault: Vault; price: bigint | undefined; onManage: () => void }) {
  const { state } = vault;
  const tier = tierInfo(state.risk);
  const url = explorerAddressUrl(vault.address);
  const net = price
    ? netValueBtc(state.vaultBalance, state.btcPosition, state.borrowedFromAave, price, state.credit)
    : undefined;

  return (
    <article className="panel flex flex-col p-5" aria-label={`Vault ${shortAddress(vault.address)}`}>
      <header className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-2">
          <h3 className="font-bold">{tier.name} risk</h3>
          {url ? (
            <a href={url} target="_blank" rel="noreferrer" className="inline-flex items-center gap-1 text-sm text-steel underline-offset-2 hover:text-ink hover:underline">
              {shortAddress(vault.address)} <ExternalLink className="size-3.5" aria-hidden />
              <span className="sr-only">(open in explorer)</span>
            </a>
          ) : (
            <span className="text-sm text-steel">{shortAddress(vault.address)}</span>
          )}
        </div>
      </header>

      <p className="mt-3">
        <span className="display text-3xl">{net === undefined ? '…' : formatBtc(net)}</span>{' '}
        <span className="font-semibold text-steel">vBTC</span>
      </p>
      <p className="text-sm text-steel">Net value after debt, at the oracle price</p>

      <div className="mt-4">
        <LeverageMeter current={state.currentLeverageBps} target={state.targetLeverageBps} max={tier.maxBps} />
      </div>

      <dl className="mt-4 grid grid-cols-2 gap-x-4 gap-y-3 border-t border-line pt-4 text-sm">
        <Figure term="Idle in vault" value={`${formatBtc(state.vaultBalance)} vBTC`} />
        <Figure term="Supplied to Aave" value={`${formatBtc(state.suppliedToAave)} vBTC`} />
        <Figure term="Debt" value={formatUsd(state.borrowedFromAave)} />
        <Figure term="Health factor" value={formatHealth(state.healthFactor)} />
        <Figure term="Position" value={`${formatBtc(state.btcPosition)} vBTC`} />
        <Figure term="Avg. buy price" value={state.avgBtcPrice > 0n ? formatUsd(state.avgBtcPrice) : 'No buys yet'} />
        {state.credit > 0n && <Figure term="Stablecoin credit" value={formatUsd(state.credit)} />}
      </dl>

      <button type="button" className="btn btn-primary mt-5 w-full" onClick={onManage}>
        Manage vault
      </button>
    </article>
  );
}

function Figure({ term, value }: { term: string; value: string }) {
  return (
    <div>
      <dt className="text-steel">{term}</dt>
      <dd className="font-semibold">{value}</dd>
    </div>
  );
}
