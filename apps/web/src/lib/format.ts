import { formatUnits, parseUnits } from 'viem';

/** vBTC and oracle prices both use 8 decimals. */
export const DECIMALS = 8;
const BPS = 10_000n;

export function formatBtc(value: bigint, maxFraction = 4): string {
  const n = Number(formatUnits(value, DECIMALS));
  return n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: maxFraction });
}

export function formatUsd(value: bigint): string {
  const n = Number(formatUnits(value, DECIMALS));
  return n.toLocaleString('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 2 });
}

/** Whole dollars, for tight labels. */
export function formatUsdWhole(value: bigint): string {
  const n = Number(formatUnits(value, DECIMALS));
  return n.toLocaleString('en-US', { style: 'currency', currency: 'USD', maximumFractionDigits: 0 });
}

/** 13_000 bps → "1.30x". */
export function formatLeverage(bps: bigint): string {
  return `${(Number(bps) / Number(BPS)).toFixed(2)}x`;
}

export function shortAddress(address: string): string {
  return `${address.slice(0, 6)}…${address.slice(-4)}`;
}

export function formatDuration(seconds: number): string {
  if (seconds <= 0) return 'now';
  const h = Math.floor(seconds / 3600);
  const m = Math.floor((seconds % 3600) / 60);
  if (h > 0) return `${h}h ${m}m`;
  if (m > 0) return `${m}m ${seconds % 60}s`;
  return `${seconds}s`;
}

/**
 * Parses user input into 8-decimal units without a float round-trip.
 * Returns null for empty, malformed, negative or over-precise input.
 */
export function parseAmount(input: string): bigint | null {
  const value = input.trim();
  if (!/^\d*\.?\d*$/.test(value) || value === '' || value === '.') return null;
  const [, fraction = ''] = value.split('.');
  if (fraction.length > DECIMALS) return null;
  return parseUnits(value, DECIMALS);
}

/** Exact decimal string for an 8-decimal amount (used by "Max"). */
export function toInput(value: bigint): string {
  return formatUnits(value, DECIMALS);
}
