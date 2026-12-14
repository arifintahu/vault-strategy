import { useAccount } from 'wagmi';
import { vaultBtc } from '@/lib/contracts';
import { formatBtc, formatDuration } from '@/lib/format';
import { useTx } from '@/hooks/useTx';
import { useWalletVbtc } from '@/hooks/useWalletVbtc';
import { Sheet } from './ui/Sheet';
import { Spinner } from './ui/Spinner';

export function FaucetDialog({ open, onClose }: { open: boolean; onClose: () => void }) {
  const { address } = useAccount();
  const { balance, canRequestFaucet, faucetWait } = useWalletVbtc(address);
  const { run, isPending } = useTx();

  const request = () => run([{ label: 'Request vBTC', request: { ...vaultBtc, functionName: 'requestFaucet' } }], 'Received 10 test vBTC.');

  return (
    <Sheet open={open} onClose={onClose} centered title="Get test vBTC" description="10 vBTC per wallet, once every 24 hours. Test token only.">
      {!address ? (
        <p className="pb-2 text-sm">Connect a wallet to request vBTC.</p>
      ) : (
        <div className="pb-2">
          <dl className="grid grid-cols-2 gap-3 rounded-xl bg-sunken p-3 text-sm">
            <div>
              <dt className="text-steel">Your balance</dt>
              <dd className="font-semibold">{balance === undefined ? '…' : `${formatBtc(balance)} vBTC`}</dd>
            </div>
            <div>
              <dt className="text-steel">Next request</dt>
              <dd className="font-semibold">{canRequestFaucet ? 'Available now' : `In ${formatDuration(faucetWait)}`}</dd>
            </div>
          </dl>
          <button type="button" className="btn btn-btc mt-4 w-full" disabled={isPending || !canRequestFaucet} onClick={request}>
            {isPending && <Spinner />}
            {isPending ? 'Requesting…' : canRequestFaucet ? 'Request 10 vBTC' : 'Come back later'}
          </button>
        </div>
      )}
    </Sheet>
  );
}
