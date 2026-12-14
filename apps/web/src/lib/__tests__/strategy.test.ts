import { describe, expect, it } from 'vitest';
import { describeSignal, ladder, leverageProgress, nextTargetBps, repayEstimate, tierInfo } from '../strategy';

describe('nextTargetBps (mirrors LeverageStrategy.rebalance)', () => {
  it('steps up on an uptrend and clamps at the tier max', () => {
    expect(nextTargetBps(10_000n, 2, 0)).toBe(10_500n);
    expect(nextTargetBps(10_500n, 1, 0)).toBe(11_000n);
    expect(nextTargetBps(11_000n, 2, 0)).toBe(11_000n);
    expect(nextTargetBps(14_000n, 2, 2)).toBe(15_000n);
  });

  it('steps down on a downtrend and never goes below 1.0x', () => {
    expect(nextTargetBps(13_000n, -1, 1)).toBe(12_000n);
    expect(nextTargetBps(10_000n, -2, 1)).toBe(10_000n);
  });

  it('holds on a neutral signal', () => {
    expect(nextTargetBps(12_000n, 0, 1)).toBe(12_000n);
  });
});

describe('describeSignal', () => {
  it('maps every signal to a trend', () => {
    expect([2, 1, 0, -1, -2].map((s) => describeSignal(s).trend)).toEqual(['up', 'up', 'flat', 'down', 'down']);
  });
});

describe('tierInfo', () => {
  it('matches the contract defaults', () => {
    expect(tierInfo(0).maxBps).toBe(11_000n);
    expect(tierInfo(1).maxBps).toBe(13_000n);
    expect(tierInfo(2).maxBps).toBe(15_000n);
    expect(() => tierInfo(3)).toThrow();
  });
});

describe('leverageProgress', () => {
  it('maps 1.0x..max onto 0..1', () => {
    expect(leverageProgress(0n, 13_000n)).toBe(0);
    expect(leverageProgress(10_000n, 13_000n)).toBe(0);
    expect(leverageProgress(11_500n, 13_000n)).toBe(0.5);
    expect(leverageProgress(13_000n, 13_000n)).toBe(1);
  });
});

describe('repayEstimate', () => {
  it('values BTC at the oracle price and caps at the debt', () => {
    const price = 60_000n * 10n ** 8n;
    expect(repayEstimate(10n ** 8n / 2n, price, 50_000n * 10n ** 8n)).toBe(30_000n * 10n ** 8n);
    expect(repayEstimate(10n ** 8n, price, 50_000n * 10n ** 8n)).toBe(50_000n * 10n ** 8n);
  });
});

describe('ladder', () => {
  it('orders points by value on a padded 0..1 scale', () => {
    const points = ladder({ price: 60n, ema20: 59n, ema50: 58n, ema200: 55n });
    const pos = Object.fromEntries(points.map((p) => [p.key, p.position]));
    expect(pos.ema200).toBeCloseTo(0.08);
    expect(pos.price).toBeCloseTo(0.92);
    expect(pos.ema50).toBeLessThan(pos.ema20);
  });

  it('centres everything when all values are equal', () => {
    expect(ladder({ price: 1n, ema20: 1n, ema50: 1n, ema200: 1n }).every((p) => p.position === 0.5)).toBe(true);
  });
});
