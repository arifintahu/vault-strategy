import type { Vault } from '@/hooks/useVaults';
import { errorMessage } from '@/lib/errors';
import { useOracle } from '@/hooks/useOracle';
import { VaultCard } from './VaultCard';

interface Props {
  vaults: Vault[];
  isLoading: boolean;
  error: Error | null;
  onManage: (vault: Vault) => void;
}

export function VaultList({ vaults, isLoading, error, onManage }: Props) {
  const { data: market } = useOracle();
  if (isLoading) {
    return (
      <div className="grid gap-4 md:grid-cols-2" aria-busy="true" aria-label="Loading vaults">
        {[0, 1].map((i) => (
          <div key={i} className="panel h-96 animate-pulse" />
        ))}
      </div>
    );
  }

  if (error) {
    return (
      <div className="panel p-5" role="alert">
        <h3 className="font-bold">Your vaults could not be loaded</h3>
        <p className="mt-1 text-sm text-steel">{errorMessage(error)} The factory may not be deployed on this network.</p>
      </div>
    );
  }

  if (vaults.length === 0) return null;

  return (
    <div className="grid gap-4 md:grid-cols-2">
      {vaults.map((vault) => (
        <VaultCard key={vault.address} vault={vault} price={market?.price} onManage={() => onManage(vault)} />
      ))}
    </div>
  );
}
