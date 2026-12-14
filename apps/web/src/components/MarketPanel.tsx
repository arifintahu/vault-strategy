import { RefreshCw } from 'lucide-react';
import { useChainTime } from '@/hooks/useChainTime';
import { useOracle } from '@/hooks/useOracle';
import { formatUsd } from '@/lib/format';
import { describeSignal, isPriceStale } from '@/lib/strategy';
import { errorMessage } from '@/lib/errors';
import { SignalBadge } from './SignalBadge';
import { TrendLadder } from './TrendLadder';

export function MarketPanel() {
  const { data, isLoading, error, refetch } = useOracle();
  const now = useChainTime();

  if (isLoading) {
    return (
      <section className="panel h-[19rem] animate-pulse p-5 sm:p-6" aria-busy="true" aria-label="Loading market data">
        <div className="h-4 w-24 rounded bg-sunken" />
        <div className="mt-4 h-12 w-56 rounded bg-sunken" />
        <div className="mt-10 h-2 rounded bg-sunken" />
      </section>
    );
  }

  if (error || !data) {
    return (
      <section className="panel p-5 sm:p-6" role="alert">
        <h2 className="font-bold">Market data is unavailable</h2>
        <p className="mt-1 text-sm text-steel">
          The oracle could not be read: {error ? errorMessage(error) : 'no data'}. Check that the chain is running
          (<code className="font-semibold">pnpm local</code>) and that the app points at the right network.
        </p>
        <button type="button" className="btn mt-4" onClick={() => refetch()}>
          <RefreshCw className="size-4" aria-hidden /> Try again
        </button>
      </section>
    );
  }

  const info = describeSignal(data.signal);
  const updated = new Date(data.lastUpdate * 1000);

  return (
    <section className="panel p-5 sm:p-6" aria-labelledby="market-title">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h2 id="market-title" className="text-sm font-semibold text-steel">
            BTC price from the oracle
          </h2>
          <p className="display mt-1 text-4xl sm:text-5xl">{formatUsd(data.price)}</p>
        </div>
        <SignalBadge trend={info.trend} label={info.label} />
      </div>

      <TrendLadder data={data} trend={info.trend} />

      <p className="mt-2 max-w-prose text-sm">{info.effect}</p>
      <p className="mt-1 text-xs text-steel">
        Updated <time dateTime={updated.toISOString()}>{updated.toLocaleString()}</time>
      </p>
      {now !== undefined && isPriceStale(data.lastUpdate, now) && (
        <p className="mt-3 rounded-lg bg-btc-soft p-3 text-sm" role="note">
          This price is more than a day old. Vaults won’t rebalance or repay until the oracle is updated.
        </p>
      )}
    </section>
  );
}
