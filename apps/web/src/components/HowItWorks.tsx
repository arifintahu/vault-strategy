import { ConnectButton } from '@rainbow-me/rainbowkit';

/** Shown before a wallet is connected. The steps are the real order of operations. */
export function HowItWorks() {
  const steps = [
    ['Open a vault', 'Pick a risk tier. The factory deploys a vault contract that only your wallet controls.'],
    ['Deposit and supply', 'Move vBTC into the vault, then supply it to Aave as collateral.'],
    ['Rebalance with the trend', 'When price clears its 20- and 50-day averages, a rebalance borrows to add BTC. Below them, it sells and repays.'],
  ] as const;
  return (
    <section className="panel p-5 sm:p-6" aria-labelledby="how-title">
      <h2 id="how-title" className="text-lg font-bold">
        How a vault works
      </h2>
      <ol className="mt-4 space-y-4">
        {steps.map(([title, body], i) => (
          <li key={title} className="flex gap-3">
            <span className="display grid size-8 shrink-0 place-items-center rounded-full bg-btc text-sm text-ink">{i + 1}</span>
            <div>
              <h3 className="font-semibold">{title}</h3>
              <p className="text-sm text-steel">{body}</p>
            </div>
          </li>
        ))}
      </ol>
      <div className="mt-6">
        <ConnectButton label="Connect wallet to start" />
      </div>
    </section>
  );
}
