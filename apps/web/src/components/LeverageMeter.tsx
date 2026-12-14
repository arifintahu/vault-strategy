import { formatLeverage } from '@/lib/format';
import { leverageProgress } from '@/lib/strategy';

/** Current leverage on a 1.0x → tier max track, with the target as a notch. */
export function LeverageMeter({ current, target, max }: { current: bigint; target: bigint; max: bigint }) {
  const now = leverageProgress(current, max);
  const goal = leverageProgress(target, max);
  return (
    <div>
      <div className="flex items-baseline justify-between text-sm">
        <span className="text-steel">Leverage</span>
        <span>
          <strong className="display text-xl">{formatLeverage(current < 10_000n ? 10_000n : current)}</strong>
          <span className="text-steel"> / {formatLeverage(max)} max</span>
        </span>
      </div>
      <div
        className="relative mt-2 h-2.5 rounded-full bg-sunken ring-1 ring-line"
        role="meter"
        aria-label="Current leverage"
        aria-valuemin={1}
        aria-valuemax={Number(max) / 10_000}
        aria-valuenow={Math.max(1, Number(current) / 10_000)}
        aria-valuetext={`${formatLeverage(current)} of ${formatLeverage(max)}, target ${formatLeverage(target)}`}
      >
        <div className="absolute inset-y-0 left-0 rounded-full bg-btc" style={{ width: `${Math.max(now * 100, 2)}%` }} />
        <div className="absolute -top-1 -bottom-1 w-0.5 -translate-x-1/2 bg-ink" style={{ left: `${goal * 100}%` }} title={`Target ${formatLeverage(target)}`} />
      </div>
      <div className="mt-1 flex justify-between text-xs text-steel">
        <span>1.00x</span>
        <span>Target {formatLeverage(target)}</span>
      </div>
    </div>
  );
}
