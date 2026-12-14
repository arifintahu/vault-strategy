import { useState } from 'react';
import { ArrowDownToLine, ArrowUpFromLine, Landmark, RefreshCcw, Undo2, Wallet } from 'lucide-react';
import clsx from 'clsx';
import { useAccount } from 'wagmi';
import { strategyAt, vaultBtc } from '@/lib/contracts';
import { formatBtc, formatLeverage, formatUsd, parseAmount, shortAddress, toInput } from '@/lib/format';
import {
  btcToClearDebt,
  cooldownRemaining,
  describeSignal,
  formatHealth,
  isPriceStale,
  nextTargetBps,
  repayEstimate,
  tierInfo,
} from '@/lib/strategy';
import { formatDuration } from '@/lib/format';
import type { OracleData } from '@/hooks/useOracle';
import { useChainTime } from '@/hooks/useChainTime';
import type { Vault } from '@/hooks/useVaults';
import { useOracle } from '@/hooks/useOracle';
import { useTx, type TxStep } from '@/hooks/useTx';
import { useWalletVbtc } from '@/hooks/useWalletVbtc';
import { Sheet } from './ui/Sheet';
import { Spinner } from './ui/Spinner';
import { SignalBadge } from './SignalBadge';

type Action = 'deposit' | 'supply' | 'withdrawAave' | 'withdraw' | 'repay' | 'rebalance';

const ACTIONS: { id: Action; label: string; icon: typeof Wallet }[] = [
  { id: 'deposit', label: 'Deposit', icon: ArrowDownToLine },
  { id: 'supply', label: 'Supply', icon: Landmark },
  { id: 'rebalance', label: 'Rebalance', icon: RefreshCcw },
  { id: 'repay', label: 'Repay debt', icon: Undo2 },
  { id: 'withdrawAave', label: 'Unsupply', icon: Wallet },
  { id: 'withdraw', label: 'Withdraw', icon: ArrowUpFromLine },
];

interface Props {
  vault: Vault | undefined;
  onClose: () => void;
}

export function ManageVault({ vault, onClose }: Props) {
  return (
    <Sheet
      open={Boolean(vault)}
      onClose={onClose}
      title="Manage vault"
      description={vault ? `${tierInfo(vault.state.risk).name}-risk vault at ${shortAddress(vault.address)}` : undefined}
    >
      {vault && <ManageBody key={vault.address} vault={vault} />}
    </Sheet>
  );
}

function ManageBody({ vault }: { vault: Vault }) {
  const [action, setAction] = useState<Action>('deposit');
  const [input, setInput] = useState('');
  const { address: account } = useAccount();
  const wallet = useWalletVbtc(account, vault.address);
  const { data: market } = useOracle();
  const now = useChainTime();
  const { run, isPending, pendingStep } = useTx();
  const { state } = vault;
  const strategy = strategyAt(vault.address);

  const spec = actionSpec(action, vault, wallet.balance ?? 0n, market, now);
  const amount = parseAmount(input);
  const amountError =
    input === ''
      ? undefined
      : amount === null
        ? 'Enter a number with up to 8 decimals.'
        : amount === 0n
          ? 'Enter an amount greater than zero.'
          : amount > spec.available
            ? `That is more than the ${formatBtc(spec.available, 8)} vBTC available.`
            : undefined;
  const canSubmit = !isPending && !spec.blocked && (action === 'rebalance' || (amount !== null && amount > 0n && !amountError));

  function submit() {
    if (!canSubmit) return;
    const steps: TxStep[] = [];
    const value = amount ?? 0n;
    switch (action) {
      case 'deposit':
        if ((wallet.allowance ?? 0n) < value) {
          steps.push({ label: 'Approve vBTC', request: { ...vaultBtc, functionName: 'approve', args: [vault.address, value] } });
        }
        steps.push({ label: 'Deposit', request: { ...strategy, functionName: 'deposit', args: [value] } });
        break;
      case 'supply':
        steps.push({ label: 'Supply to Aave', request: { ...strategy, functionName: 'supplyToAave', args: [value] } });
        break;
      case 'withdrawAave':
        steps.push({ label: 'Unsupply', request: { ...strategy, functionName: 'withdrawFromAave', args: [value] } });
        break;
      case 'withdraw':
        steps.push({ label: 'Withdraw', request: { ...strategy, functionName: 'withdraw', args: [value] } });
        break;
      case 'repay':
        steps.push({ label: 'Repay debt', request: { ...strategy, functionName: 'repayDebt', args: [value] } });
        break;
      case 'rebalance':
        steps.push({ label: 'Rebalance', request: { ...strategy, functionName: 'rebalance' } });
        break;
    }
    void run(steps, spec.done).then((ok) => ok && setInput(''));
  }

  return (
    <div className="pb-2">
      <dl className="grid grid-cols-2 gap-2 rounded-xl bg-sunken p-3 text-sm sm:grid-cols-4">
        <Stat term="Idle" value={formatBtc(state.vaultBalance)} unit="vBTC" />
        <Stat term="In Aave" value={formatBtc(state.suppliedToAave)} unit="vBTC" />
        <Stat term="Debt" value={formatUsd(state.borrowedFromAave)} />
        <Stat term="Health" value={formatHealth(state.healthFactor)} />
      </dl>

      <div role="radiogroup" aria-label="Action" className="mt-4 grid grid-cols-3 gap-2">
        {ACTIONS.map(({ id, label, icon: Icon }) => (
          <button
            key={id}
            type="button"
            role="radio"
            aria-checked={action === id}
            onClick={() => {
              setAction(id);
              setInput('');
            }}
            className={clsx(
              'flex min-h-16 cursor-pointer flex-col items-center justify-center gap-1 rounded-(--radius-control) border px-1 text-sm font-semibold transition-colors',
              action === id ? 'border-ink bg-ink text-white' : 'border-line-strong hover:border-ink',
            )}
          >
            <Icon className="size-5" aria-hidden />
            {label}
          </button>
        ))}
      </div>

      <form
        className="mt-5"
        onSubmit={(e) => {
          e.preventDefault();
          submit();
        }}
      >
        <h3 className="font-bold">{spec.title}</h3>
        <p className="mt-0.5 text-sm text-steel">{spec.explain}</p>

        {action === 'rebalance' ? (
          <RebalancePreview vault={vault} signal={market?.signal} />
        ) : (
          <div className="mt-4">
            <div className="flex items-baseline justify-between gap-2">
              <label htmlFor="amount" className="text-sm font-semibold">
                Amount
              </label>
              <span className="text-sm text-steel">
                {spec.availableLabel}: {formatBtc(spec.available, 8)} vBTC
              </span>
            </div>
            <div className="relative mt-1.5">
              <input
                id="amount"
                className="field pr-28"
                inputMode="decimal"
                autoComplete="off"
                placeholder="0.00"
                value={input}
                disabled={spec.blocked !== undefined}
                aria-invalid={amountError ? true : undefined}
                aria-describedby={amountError ? 'amount-error' : undefined}
                onChange={(e) => setInput(e.target.value.replace(',', '.'))}
              />
              <span className="pointer-events-none absolute top-1/2 right-16 -translate-y-1/2 text-sm text-steel">vBTC</span>
              <button
                type="button"
                className="absolute top-1/2 right-1.5 min-h-9 -translate-y-1/2 cursor-pointer rounded-md px-2.5 text-sm font-bold hover:bg-sunken disabled:opacity-45"
                onClick={() => setInput(toInput(spec.available))}
                disabled={spec.available === 0n || spec.blocked !== undefined}
              >
                Max
              </button>
            </div>
            {amountError && (
              <p id="amount-error" role="alert" className="mt-1.5 text-sm font-medium text-bear">
                {amountError}
              </p>
            )}
            {action === 'repay' && market && amount !== null && amount > 0n && !amountError && (
              <p className="mt-2 text-sm">
                Sells {formatBtc(amount, 8)} vBTC at {formatUsd(market.price)} and repays about{' '}
                <strong>{formatUsd(repayEstimate(amount, market.price, state.borrowedFromAave))}</strong>
                {amount === spec.available && amount === btcToClearDebt(state.borrowedFromAave, market.price, state.credit)
                  ? ', clearing the debt.'
                  : '.'}{' '}
                Sold vBTC leaves the vault.
              </p>
            )}
          </div>
        )}

        {spec.blocked && (
          <p className="mt-3 rounded-lg bg-btc-soft p-3 text-sm" role="note">
            {spec.blocked}
          </p>
        )}

        <button type="submit" className="btn btn-btc mt-5 w-full" disabled={!canSubmit}>
          {pendingStep ? <Spinner /> : null}
          {pendingStep
            ? `${pendingStep.label}${pendingStep.total > 1 ? ` (${pendingStep.index + 1} of ${pendingStep.total})` : ''}: confirm in wallet…`
            : spec.cta}
        </button>
        {action === 'deposit' && (wallet.allowance ?? 0n) < (amount ?? 0n) && !pendingStep && (
          <p className="mt-2 text-center text-xs text-steel">Two transactions: approve vBTC, then deposit.</p>
        )}
      </form>
    </div>
  );
}

function RebalancePreview({ vault, signal }: { vault: Vault; signal: number | undefined }) {
  if (signal === undefined) return <p className="mt-4 text-sm text-steel">Loading the market signal…</p>;
  const info = describeSignal(signal);
  const next = nextTargetBps(vault.state.targetLeverageBps, signal, vault.state.risk);
  const change = next === vault.state.targetLeverageBps ? 'stays at' : 'moves to';
  return (
    <div className="mt-4 rounded-xl border border-line p-4">
      <SignalBadge trend={info.trend} label={info.label} />
      <p className="mt-3 text-sm">
        Target leverage {change}{' '}
        <strong className="display text-lg">{formatLeverage(next)}</strong>
        {next !== vault.state.targetLeverageBps && <span className="text-steel"> from {formatLeverage(vault.state.targetLeverageBps)}</span>}.
      </p>
    </div>
  );
}

function Stat({ term, value, unit }: { term: string; value: string; unit?: string }) {
  return (
    <div className="min-w-0">
      <dt className="text-steel">{term}</dt>
      <dd className="truncate font-semibold" title={unit ? `${value} ${unit}` : value}>
        {value}
        {unit && <span className="sr-only"> {unit}</span>}
      </dd>
    </div>
  );
}

interface ActionSpec {
  title: string;
  explain: string;
  availableLabel: string;
  available: bigint;
  cta: string;
  done: string;
  blocked?: string;
}

function actionSpec(
  action: Action,
  vault: Vault,
  walletBalance: bigint,
  market: OracleData | undefined,
  now: number | undefined,
): ActionSpec {
  const s = vault.state;
  const stale = market !== undefined && now !== undefined && isPriceStale(market.lastUpdate, now);
  switch (action) {
    case 'deposit':
      return {
        title: 'Deposit from your wallet',
        explain: 'vBTC lands as idle balance in the vault. It earns nothing until you supply it.',
        availableLabel: 'In wallet',
        available: walletBalance,
        cta: 'Deposit',
        done: 'Deposited into the vault.',
        blocked: walletBalance === 0n ? 'Your wallet has no vBTC. Get test vBTC from the faucet first.' : undefined,
      };
    case 'supply':
      return {
        title: 'Supply idle balance to Aave',
        explain: 'Supplied vBTC is the collateral that rebalances borrow against.',
        availableLabel: 'Idle',
        available: s.vaultBalance,
        cta: 'Supply to Aave',
        done: 'Supplied to Aave.',
        blocked: s.vaultBalance === 0n ? 'There is no idle balance. Deposit first.' : undefined,
      };
    case 'withdrawAave':
      return {
        title: 'Move collateral back to the vault',
        explain: 'Takes vBTC out of Aave and returns it to the idle balance.',
        availableLabel: 'In Aave',
        available: s.suppliedToAave,
        cta: 'Unsupply',
        done: 'Moved back to the vault.',
        blocked:
          s.borrowedFromAave > 0n
            ? 'The vault has debt. Repay it before moving collateral out of Aave.'
            : s.suppliedToAave === 0n
              ? 'Nothing is supplied to Aave.'
              : undefined,
      };
    case 'withdraw':
      return {
        title: 'Withdraw to your wallet',
        explain: 'Only idle balance can be withdrawn. Unsupply from Aave first to free more.',
        availableLabel: 'Idle',
        available: s.vaultBalance,
        cta: 'Withdraw',
        done: 'Withdrawn to your wallet.',
        blocked: s.vaultBalance === 0n ? 'There is no idle balance to withdraw.' : undefined,
      };
    case 'repay': {
      // Never offer more than clears the debt: the contract would sell only that much anyway.
      // Sellable = idle + position (purchased BTC is sold first, then idle, then collateral).
      const sellable = s.vaultBalance + s.btcPosition;
      const needed = market ? btcToClearDebt(s.borrowedFromAave, market.price, s.credit) : 0n;
      // Credit alone may clear the debt; the contract still needs a non-zero amount to run.
      const offer = s.borrowedFromAave > 0n && needed === 0n ? 1n : needed;
      return {
        title: 'Repay debt by selling vBTC',
        explain:
          'Uses your stablecoin credit first, then sells at the oracle price: the BTC the debt bought, then idle vBTC, then collateral from Aave.',
        availableLabel: 'Needed to clear debt',
        available: offer < sellable ? offer : sellable,
        cta: 'Repay debt',
        done: 'Debt repaid.',
        blocked:
          s.borrowedFromAave === 0n
            ? 'This vault has no debt.'
            : stale
              ? 'The oracle price is more than a day old. Repaying waits for a fresh price.'
              : !market
                ? 'Loading the oracle price…'
                : undefined,
      };
    }
    case 'rebalance': {
      const goingUp = market !== undefined && market.signal > 0 && s.targetLeverageBps < tierInfo(s.risk).maxBps;
      const wait = now === undefined ? 0 : cooldownRemaining(s.lastLeverageIncrease, now);
      return {
        title: 'Rebalance on the current signal',
        explain:
          'Anyone can trigger this. It moves target leverage one step with the trend. Steps up are limited to one per hour; steps down are never delayed.',
        availableLabel: '',
        available: 0n,
        cta: 'Rebalance now',
        done: 'Vault rebalanced.',
        blocked:
          s.suppliedToAave === 0n
            ? 'Supply vBTC to Aave first: rebalancing borrows against that collateral.'
            : stale
              ? 'The oracle price is more than a day old. Rebalancing waits for a fresh price.'
              : goingUp && wait > 0
                ? `Leverage stepped up recently. The next step up is allowed in ${formatDuration(wait)}.`
                : undefined,
      };
    }
  }
}
