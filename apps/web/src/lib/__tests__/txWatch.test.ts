import { describe, expect, it } from 'vitest';
import type { Hash, PublicClient } from 'viem';
import { hasNonceGap, NonceGapError, waitForReceipt } from '../txWatch';

const HASH = '0x921b43ea82f28bb5126691feae77f67fefae0474d0efbbba34338445cbf9b49a' as Hash;
const never = () => new Promise<never>(() => {});

function client(overrides: Partial<Record<'waitForTransactionReceipt' | 'getTransaction' | 'getTransactionCount', unknown>>) {
  return {
    waitForTransactionReceipt: never,
    getTransaction: never,
    getTransactionCount: never,
    ...overrides,
  } as unknown as PublicClient;
}

describe('hasNonceGap', () => {
  it('flags only nonces ahead of the chain', () => {
    expect(hasNonceGap(53, 6)).toBe(true);
    expect(hasNonceGap(6, 6)).toBe(false);
    expect(hasNonceGap(5, 6)).toBe(false);
  });
});

describe('waitForReceipt', () => {
  it('returns the receipt when the transaction is mined', async () => {
    const receipt = { status: 'success' };
    await expect(waitForReceipt(client({ waitForTransactionReceipt: async () => receipt }), HASH)).resolves.toBe(receipt);
  });

  it('fails fast when the wallet skipped nonces (the "Creating vault…" hang after a chain reset)', async () => {
    const c = client({
      getTransaction: async () => ({ nonce: 53, blockNumber: null, from: '0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266' }),
      getTransactionCount: async () => 6,
    });
    const error = await waitForReceipt(c, HASH).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(NonceGapError);
    expect((error as NonceGapError).message).toContain('nonce 53, but the chain expects 6');
  }, 10_000);
});
