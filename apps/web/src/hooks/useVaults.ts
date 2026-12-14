import type { Address } from 'viem';
import { useReadContract, useReadContracts } from 'wagmi';
import { factory, strategyAt } from '@/lib/contracts';

export interface VaultState {
  vaultBalance: bigint;
  suppliedToAave: bigint;
  borrowedFromAave: bigint;
  btcPosition: bigint;
  targetLeverageBps: bigint;
  currentLeverageBps: bigint;
  avgBtcPrice: bigint;
  risk: number;
}

export interface Vault {
  address: Address;
  state: VaultState;
}

export function useVaults(owner: Address | undefined) {
  const list = useReadContract({
    ...factory,
    functionName: 'getVaultsByOwner',
    args: owner ? [owner] : undefined,
    query: { enabled: Boolean(owner) },
  });
  const addresses = list.data ?? [];

  const states = useReadContracts({
    contracts: addresses.map((address) => ({ ...strategyAt(address), functionName: 'getVaultState' as const })),
    allowFailure: false,
    query: { enabled: addresses.length > 0 },
  });

  const vaults: Vault[] =
    states.data?.map((s, i) => ({
      address: addresses[i],
      state: {
        vaultBalance: s[0],
        suppliedToAave: s[1],
        borrowedFromAave: s[2],
        btcPosition: s[3],
        targetLeverageBps: s[4],
        currentLeverageBps: s[5],
        avgBtcPrice: s[6],
        risk: Number(s[7]),
      },
    })) ?? [];

  return {
    vaults,
    isLoading: list.isLoading || (addresses.length > 0 && states.isLoading),
    error: list.error ?? states.error,
  };
}
