import type { Address } from 'viem';
import { useReadContract, useReadContracts } from 'wagmi';
import { aave, factory, strategyAt } from '@/lib/contracts';

export interface VaultState {
  vaultBalance: bigint;
  suppliedToAave: bigint;
  borrowedFromAave: bigint;
  btcPosition: bigint;
  targetLeverageBps: bigint;
  currentLeverageBps: bigint;
  avgBtcPrice: bigint;
  risk: number;
  /** Chain timestamp of the last leverage increase (0 if never). */
  lastLeverageIncrease: number;
  /** Aave health factor, 1e18-scaled; max uint without debt. */
  healthFactor: bigint;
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

  // Three reads per vault: state, last leverage increase, Aave account data.
  const states = useReadContracts({
    contracts: addresses.flatMap((address) => [
      { ...strategyAt(address), functionName: 'getVaultState' as const },
      { ...strategyAt(address), functionName: 'lastLeverageIncrease' as const },
      { ...aave, functionName: 'getUserAccountData' as const, args: [address] as const },
    ]),
    allowFailure: false,
    query: { enabled: addresses.length > 0 },
  });

  const vaults: Vault[] = [];
  if (states.data) {
    for (let i = 0; i < addresses.length; i++) {
      const s = states.data[i * 3] as readonly [bigint, bigint, bigint, bigint, bigint, bigint, bigint, number];
      const last = states.data[i * 3 + 1] as bigint;
      const account = states.data[i * 3 + 2] as readonly [bigint, bigint, bigint, bigint];
      vaults.push({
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
          lastLeverageIncrease: Number(last),
          healthFactor: account[3],
        },
      });
    }
  }

  return {
    vaults,
    isLoading: list.isLoading || (addresses.length > 0 && states.isLoading),
    error: list.error ?? states.error,
  };
}
