import { describe, expect, it } from 'vitest';
import { formatBtc, formatDuration, formatLeverage, formatUsd, parseAmount, shortAddress, toInput } from '../format';

describe('parseAmount', () => {
  it('parses decimals exactly, without float rounding', () => {
    expect(parseAmount('1')).toBe(100_000_000n);
    expect(parseAmount('0.1')).toBe(10_000_000n);
    expect(parseAmount('0.29')).toBe(29_000_000n); // 0.29 * 1e8 is 28999999.999… as a float
    expect(parseAmount('12.00000001')).toBe(1_200_000_001n);
    expect(parseAmount('.5')).toBe(50_000_000n);
  });

  it('rejects empty, malformed, negative and over-precise input', () => {
    for (const bad of ['', ' ', '.', 'abc', '-1', '1e3', '1.2.3', '0.000000001']) {
      expect(parseAmount(bad)).toBeNull();
    }
  });

  it('round-trips with toInput', () => {
    expect(parseAmount(toInput(123_456_789n))).toBe(123_456_789n);
  });
});

describe('formatting', () => {
  it('formats amounts, prices and leverage', () => {
    expect(formatBtc(150_000_000n)).toBe('1.50');
    expect(formatBtc(123_456_789n)).toBe('1.2346');
    expect(formatUsd(6_000_000_000_000n)).toBe('$60,000.00');
    expect(formatLeverage(13_000n)).toBe('1.30x');
    expect(shortAddress('0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266')).toBe('0xf39F…2266');
  });

  it('formats durations', () => {
    expect(formatDuration(0)).toBe('now');
    expect(formatDuration(45)).toBe('45s');
    expect(formatDuration(125)).toBe('2m 5s');
    expect(formatDuration(86_399)).toBe('23h 59m');
  });
});
