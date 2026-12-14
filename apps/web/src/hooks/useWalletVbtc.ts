import type { Address } from 'viem';
import { useReadContracts } from 'wagmi';
import { vaultBtc } from '@/lib/contracts';

/** The connected wallet's vBTC balance, faucet status and (optionally) allowance for a spender. */
export function useWalletVbtc(account: Address | undefined, spender?: Address) {
  const query = useReadContracts({
    contracts: account
      ? [
          { ...vaultBtc, functionName: 'balanceOf', args: [account] },
          { ...vaultBtc, functionName: 'canRequestFaucet', args: [account] },
          { ...vaultBtc, functionName: 'allowance', args: [account, spender ?? account] },
        ]
      : [],
    allowFailure: false,
    query: { enabled: Boolean(account) },
  });

  const [balance, faucet, allowance] = query.data ?? [];
  return {
    balance: balance as bigint | undefined,
    canRequestFaucet: faucet ? (faucet as readonly [boolean, bigint])[0] : false,
    faucetWait: faucet ? Number((faucet as readonly [boolean, bigint])[1]) : 0,
    allowance: allowance as bigint | undefined,
    isLoading: query.isLoading,
  };
}
