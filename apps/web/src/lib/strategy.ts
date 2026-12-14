import { RiskTier } from '@vault-strategy/contracts';

export const ONE_X_BPS = 10_000n;
/** Mirrors LeverageStrategy constants. */
export const REBALANCE_COOLDOWN = 3_600;
export const MAX_ORACLE_AGE = 86_400;
const ONE_BTC = 10n ** 8n;

export interface TierInfo {
  tier: RiskTier;
  name: string;
  maxBps: bigint;
  stepBps: bigint;
  summary: string;
}

/** Mirrors the defaults set in LeverageStrategy's constructor. */
export const TIERS: Record<RiskTier, TierInfo> = {
  [RiskTier.Low]: { tier: RiskTier.Low, name: 'Low', maxBps: 11_000n, stepBps: 500n, summary: 'Up to 1.1x, in 0.05x steps' },
  [RiskTier.Medium]: { tier: RiskTier.Medium, name: 'Medium', maxBps: 13_000n, stepBps: 1_000n, summary: 'Up to 1.3x, in 0.1x steps' },
  [RiskTier.High]: { tier: RiskTier.High, name: 'High', maxBps: 15_000n, stepBps: 1_000n, summary: 'Up to 1.5x, in 0.1x steps' },
};

export function tierInfo(risk: number): TierInfo {
  const info = TIERS[risk as RiskTier];
  if (!info) throw new Error(`Unknown risk tier ${risk}`);
  return info;
}

export type Trend = 'up' | 'flat' | 'down';

export interface SignalInfo {
  signal: number;
  label: string;
  trend: Trend;
  /** What the next rebalance will do, in plain words. */
  effect: string;
}

/** OracleEMA.getSignal(): 2 strong bullish … -2 strong bearish. */
export function describeSignal(signal: number): SignalInfo {
  switch (signal) {
    case 2:
      return { signal, label: 'Strong uptrend', trend: 'up', effect: 'Price is above all three averages. A rebalance adds one leverage step.' };
    case 1:
      return { signal, label: 'Uptrend', trend: 'up', effect: 'Price is above the 20- and 50-day averages. A rebalance adds one leverage step.' };
    case -1:
      return { signal, label: 'Downtrend', trend: 'down', effect: 'Price is below the 20- and 50-day averages. A rebalance removes one leverage step.' };
    case -2:
      return { signal, label: 'Strong downtrend', trend: 'down', effect: 'Price is below all three averages. A rebalance removes one leverage step.' };
    default:
      return { signal, label: 'No clear trend', trend: 'flat', effect: 'The averages disagree. A rebalance keeps leverage where it is.' };
  }
}

/**
 * Target leverage after one rebalance, matching LeverageStrategy.rebalance(): one step toward the tier max
 * on an uptrend, one step toward 1.0x on a downtrend, unchanged otherwise.
 */
export function nextTargetBps(currentTarget: bigint, signal: number, risk: number): bigint {
  const { maxBps, stepBps } = tierInfo(risk);
  if (signal > 0 && currentTarget < maxBps) return currentTarget + stepBps > maxBps ? maxBps : currentTarget + stepBps;
  if (signal < 0 && currentTarget > ONE_X_BPS) {
    const next = currentTarget > stepBps ? currentTarget - stepBps : ONE_X_BPS;
    return next < ONE_X_BPS ? ONE_X_BPS : next;
  }
  return currentTarget;
}

/** Position of `bps` on a 1.0x → `maxBps` meter, 0..1. */
export function leverageProgress(bps: bigint, maxBps: bigint): number {
  if (bps <= ONE_X_BPS) return 0;
  if (bps >= maxBps) return 1;
  return Number(bps - ONE_X_BPS) / Number(maxBps - ONE_X_BPS);
}

/**
 * BTC that must be sold at `price` to clear `debt`, after the vault's stablecoin `credit` is applied
 * (rounded up, as LeverageStrategy.repayDebt does).
 */
export function btcToClearDebt(debt: bigint, price: bigint, credit = 0n): bigint {
  const owed = debt > credit ? debt - credit : 0n;
  if (owed === 0n || price <= 0n) return 0n;
  return (owed * ONE_BTC + price - 1n) / price;
}

/**
 * What the owner's BTC is worth after paying the debt: idle + position + credit − debt at `price`, floored at zero.
 * The purchased part of `btcPosition` is simulated, so this is a valuation, not a withdrawable amount.
 */
export function netValueBtc(idle: bigint, position: bigint, debt: bigint, price: bigint, credit = 0n): bigint {
  const creditBtc = price > 0n ? (credit * ONE_BTC) / price : 0n;
  const net = idle + position + creditBtc - btcToClearDebt(debt, price);
  return net > 0n ? net : 0n;
}

/** Seconds until the next leverage increase is allowed (0 when allowed now). */
export function cooldownRemaining(lastIncrease: number, now: number): number {
  if (lastIncrease === 0) return 0;
  return Math.max(0, lastIncrease + REBALANCE_COOLDOWN - now);
}

export function isPriceStale(lastUpdate: number, now: number): boolean {
  return now - lastUpdate > MAX_ORACLE_AGE;
}

/** 1e18-scaled health factor as text; "No debt" for the max value. */
export function formatHealth(hf: bigint): string {
  if (hf >= 2n ** 255n) return 'No debt';
  return (Number(hf / 10n ** 14n) / 10_000).toFixed(2);
}

/** USD debt that selling `btcAmount` repays at `price`, capped at the debt (LeverageStrategy.repayDebt). */
export function repayEstimate(btcAmount: bigint, price: bigint, debt: bigint): bigint {
  const usd = (btcAmount * price) / 10n ** 8n;
  return usd > debt ? debt : usd;
}

export interface LadderPoint {
  key: 'price' | 'ema20' | 'ema50' | 'ema200';
  label: string;
  value: bigint;
  /** 0..1 along the ladder. */
  position: number;
}

/** Places price and the three EMAs on one shared scale with 8% padding at both ends. */
export function ladder(values: { price: bigint; ema20: bigint; ema50: bigint; ema200: bigint }): LadderPoint[] {
  const entries: [LadderPoint['key'], string, bigint][] = [
    ['ema200', '200-day', values.ema200],
    ['ema50', '50-day', values.ema50],
    ['ema20', '20-day', values.ema20],
    ['price', 'Price', values.price],
  ];
  const nums = entries.map(([, , v]) => Number(v));
  const min = Math.min(...nums);
  const max = Math.max(...nums);
  const span = max - min;
  return entries.map(([key, label, value]) => ({
    key,
    label,
    value,
    position: span === 0 ? 0.5 : 0.08 + (0.84 * (Number(value) - min)) / span,
  }));
}
