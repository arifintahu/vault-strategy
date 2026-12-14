import { useState } from 'react';
import { Droplet } from 'lucide-react';
import { ConnectButton } from '@rainbow-me/rainbowkit';
import { BrandMark } from './BrandMark';
import { FaucetDialog } from './FaucetDialog';

export function Header() {
  const [faucetOpen, setFaucetOpen] = useState(false);
  return (
    <header className="sticky top-0 z-30 border-b border-line bg-paper/90 backdrop-blur supports-[backdrop-filter]:bg-paper/75">
      <div className="mx-auto flex h-16 max-w-6xl items-center justify-between gap-3 px-4 sm:px-6">
        <a href="/" className="flex items-center gap-2.5 rounded-md">
          <BrandMark className="size-8" />
          <span className="display text-lg whitespace-nowrap max-[400px]:sr-only">Vault Strategy</span>
        </a>
        <div className="flex items-center gap-2">
          <button type="button" className="btn px-3" onClick={() => setFaucetOpen(true)}>
            <Droplet className="size-4" aria-hidden />
            <span className="hidden sm:inline">Test vBTC</span>
            <span className="sr-only sm:hidden">Get test vBTC</span>
          </button>
          <ConnectButton chainStatus="icon" showBalance={false} accountStatus={{ smallScreen: 'avatar', largeScreen: 'address' }} />
        </div>
      </div>
      <FaucetDialog open={faucetOpen} onClose={() => setFaucetOpen(false)} />
    </header>
  );
}
