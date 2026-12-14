import clsx from 'clsx';
import { formatUsd, formatUsdWhole } from '@/lib/format';
import { ladder, type LadderPoint, type Trend } from '@/lib/strategy';
import type { OracleData } from '@/hooks/useOracle';

/**
 * Price and the three moving averages on one scale. Averages sit below the rail, price above it,
 * so the reader sees which averages the price has cleared.
 */
export function TrendLadder({ data, trend }: { data: OracleData; trend: Trend }) {
  const points = ladder(data);
  const price = points.find((p) => p.key === 'price')!;
  // Sorted left to right; a label too close to its left neighbour drops to a second row.
  const emas = points
    .filter((p) => p.key !== 'price')
    .sort((a, b) => a.position - b.position)
    .reduce<(LadderPoint & { row: number })[]>((acc, p) => {
      const prev = acc.at(-1);
      const row = prev && prev.row === 0 && p.position - prev.position < 0.24 ? 1 : 0;
      return [...acc, { ...p, row }];
    }, []);
  const twoRows = emas.some((p) => p.row === 1);
  const tone = trend === 'up' ? 'bg-bull' : trend === 'down' ? 'bg-bear' : 'bg-steel';

  return (
    <figure className="mt-6">
      <div className={clsx('relative', twoRows ? 'h-36' : 'h-28')} role="img" aria-label={ladderSummary(data)}>
        {/* price marker above the rail */}
        <div className="absolute top-0 -translate-x-1/2 text-center" style={{ left: `${price.position * 100}%` }}>
          <span className={clsx('block rounded-md px-2 py-0.5 text-xs font-bold whitespace-nowrap text-white', tone)}>Price</span>
          <span className={clsx('mx-auto block h-5 w-0.5', tone)} />
        </div>
        {/* rail */}
        <div className="absolute inset-x-0 top-[2.6rem] h-2 rounded-full bg-sunken ring-1 ring-line" />
        {emas.map((p) => (
          <div key={p.key} className="absolute top-[2.35rem] -translate-x-1/2 text-center" style={{ left: `${p.position * 100}%` }}>
            <span className="mx-auto block size-3.5 rounded-full border-2 border-ink bg-surface" />
            {p.row === 1 && <span className="mx-auto block h-8 w-px bg-line-strong" aria-hidden />}
            <span className="mt-1.5 block text-xs font-semibold whitespace-nowrap">{p.label}</span>
            <span className="block text-xs whitespace-nowrap text-steel">{formatUsdWhole(p.value)}</span>
          </div>
        ))}
      </div>
      <figcaption className="sr-only">{ladderSummary(data)}</figcaption>
    </figure>
  );
}

function ladderSummary(d: OracleData): string {
  const rel = (ema: bigint, name: string) => `${d.price > ema ? 'above' : d.price < ema ? 'below' : 'equal to'} the ${name} average`;
  return `Price ${formatUsd(d.price)} is ${rel(d.ema20, '20-day')}, ${rel(d.ema50, '50-day')} and ${rel(d.ema200, '200-day')}.`;
}
