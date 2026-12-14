import { useState } from 'react';
import type { Address } from 'viem';
import { useAccount } from 'wagmi';
import { CreateVault } from '@/components/CreateVault';
import { Header } from '@/components/Header';
import { HowItWorks } from '@/components/HowItWorks';
import { ManageVault } from '@/components/ManageVault';
import { MarketPanel } from '@/components/MarketPanel';
import { VaultList } from '@/components/VaultList';
import { useVaults } from '@/hooks/useVaults';

export default function App() {
  const { address, isConnected } = useAccount();
  const { vaults, isLoading, error } = useVaults(address);
  const [managing, setManaging] = useState<Address | null>(null);
  // Look the vault up on every render so the sheet shows fresh state after each transaction.
  const managed = vaults.find((v) => v.address === managing);
  const hasVaults = vaults.length > 0;

  return (
    <>
      <a href="#main" className="sr-only focus:not-sr-only focus:fixed focus:top-2 focus:left-2 focus:z-50 focus:rounded-md focus:bg-surface focus:px-3 focus:py-2">
        Skip to content
      </a>
      <Header />
      <main id="main" className="mx-auto max-w-6xl px-4 pt-6 pb-24 sm:px-6 lg:pt-10">
        <div className="grid gap-6 lg:grid-cols-[minmax(0,5fr)_minmax(0,7fr)] lg:items-start">
          <div className="space-y-6 lg:sticky lg:top-24">
            <MarketPanel />
            {isConnected && hasVaults && <CreateVault compact />}
          </div>

          <div className="space-y-4">
            <div className="flex items-baseline justify-between">
              <h1 className="display text-2xl sm:text-3xl">Your vaults</h1>
              {hasVaults && <span className="text-sm text-steel">{vaults.length} open</span>}
            </div>
            {!isConnected ? (
              <HowItWorks />
            ) : (
              <>
                <VaultList vaults={vaults} isLoading={isLoading} error={error} onManage={(v) => setManaging(v.address)} />
                {!isLoading && !error && !hasVaults && <CreateVault />}
              </>
            )}
          </div>
        </div>
      </main>
      <footer className="border-t border-line">
        <p className="mx-auto max-w-6xl px-4 py-6 text-sm text-steel sm:px-6">
          Demo protocol: vBTC, the lending pool and the oracle are test contracts. Swaps are simulated.
        </p>
      </footer>
      <ManageVault vault={managed} onClose={() => setManaging(null)} />
    </>
  );
}
