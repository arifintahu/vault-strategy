import type { Hash, PublicClient } from 'viem';

/** A transaction the chain can't mine because the wallet skipped nonces (usually after the local chain reset). */
export class NonceGapError extends Error {
  constructor(
    readonly txNonce: number,
    readonly chainNonce: number,
  ) {
    super(
      `Your wallet sent this transaction with nonce ${txNonce}, but the chain expects ${chainNonce}, so it can’t be ` +
        'mined. This happens when the local chain restarts and the wallet remembers the old one. Clear the account’s ' +
        'activity or pending transactions in your wallet (MetaMask: Settings → Advanced → Clear activity tab data), ' +
        'then try again.',
    );
    this.name = 'NonceGapError';
  }
}

/** True when a transaction's nonce is ahead of the next nonce the chain will accept from its sender. */
export function hasNonceGap(txNonce: number, chainNonce: number): boolean {
  return txNonce > chainNonce;
}

const RECEIPT_TIMEOUT_MS = 120_000;
const GAP_CHECK_DELAY_MS = 3_000;

/**
 * Waits for a receipt, but fails fast with NonceGapError if the node holds the transaction behind a nonce gap
 * (it would never be mined), and fails after RECEIPT_TIMEOUT_MS instead of spinning forever.
 */
export async function waitForReceipt(client: PublicClient, hash: Hash) {
  const receipt = client.waitForTransactionReceipt({ hash, timeout: RECEIPT_TIMEOUT_MS });

  const gap = (async () => {
    await new Promise((r) => setTimeout(r, GAP_CHECK_DELAY_MS));
    const tx = await client.getTransaction({ hash }).catch(() => undefined);
    if (!tx || tx.blockNumber !== null) return new Promise<never>(() => {});
    const chainNonce = await client.getTransactionCount({ address: tx.from, blockTag: 'pending' });
    if (hasNonceGap(tx.nonce, chainNonce)) throw new NonceGapError(tx.nonce, chainNonce);
    return new Promise<never>(() => {});
  })();

  return Promise.race([receipt, gap]);
}
