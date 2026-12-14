import { defineChain } from 'viem';

export const CHAIN_ID = Number(import.meta.env.VITE_CHAIN_ID ?? 31337);
export const RPC_URL = import.meta.env.VITE_RPC_URL ?? 'http://127.0.0.1:8545';
export const EXPLORER_URL = import.meta.env.VITE_BLOCK_EXPLORER_URL;

export const chain = defineChain({
  id: CHAIN_ID,
  name: import.meta.env.VITE_CHAIN_NAME ?? 'Anvil (local)',
  nativeCurrency: { name: 'Ether', symbol: 'ETH', decimals: 18 },
  rpcUrls: { default: { http: [RPC_URL] } },
  blockExplorers: EXPLORER_URL ? { default: { name: 'Explorer', url: EXPLORER_URL } } : undefined,
  testnet: true,
});

export function explorerAddressUrl(address: string): string | undefined {
  return EXPLORER_URL ? `${EXPLORER_URL}/address/${address}` : undefined;
}

export function explorerTxUrl(hash: string): string | undefined {
  return EXPLORER_URL ? `${EXPLORER_URL}/tx/${hash}` : undefined;
}
