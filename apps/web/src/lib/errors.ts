import {
  BaseError,
  ContractFunctionRevertedError,
  UserRejectedRequestError,
  WaitForTransactionReceiptTimeoutError,
} from 'viem';

/** Contract revert reasons → what the person can do about them. */
const REVERT_MESSAGES: Record<string, string> = {
  ZERO: 'Enter an amount greater than zero.',
  ONLY_OWNER: 'Only the vault owner can do this. Switch to the wallet that created the vault.',
  INSUFFICIENT_VAULT_BALANCE: 'Not enough idle balance in the vault. Withdraw from Aave first.',
  INSUFFICIENT_SUPPLIED: 'That is more than the vault has supplied to Aave.',
  MUST_REPAY_DEBT_FIRST: 'Repay the vault’s debt before withdrawing from Aave.',
  NO_DEBT: 'This vault has no debt to repay.',
  INSUFFICIENT_BTC: 'The vault does not hold that much vBTC.',
  NO_COLLATERAL: 'Supply vBTC to Aave before rebalancing.',
  BORROW_LIMIT: 'This rebalance would borrow past the 75% loan-to-value limit.',
  UNHEALTHY: 'This would leave the Aave position under its liquidation threshold.',
  FAUCET_COOLDOWN: 'The faucet allows one request every 24 hours.',
  BAL_LOW: 'Your wallet does not hold enough vBTC.',
  ALLOW_LOW: 'The vault is not approved to move that much vBTC. Try again to approve it.',
  INVALID_PRICE: 'The oracle has no valid price.',
  STALE_PRICE: 'The oracle price is more than a day old. Rebalancing and repaying wait for a fresh price.',
  REBALANCE_COOLDOWN: 'Leverage can step up once an hour. Try again after the cooldown.',
  HEALTH_FLOOR: 'Adding leverage now would push the health factor below 1.5, so the vault holds its level.',
  INSOLVENT: 'The vault’s collateral no longer covers its debt.',
  LEVERAGE_ABOVE_TIER: 'Reduce leverage below the new tier’s cap before switching tiers.',
  NOTHING_TO_SKIM: 'There are no untracked vBTC in this vault.',
  PRICE_DEVIATION: 'The new price moves more than 20% from the last one.',
};

export function errorMessage(error: unknown): string {
  if (error instanceof BaseError) {
    if (error.walk((e) => e instanceof UserRejectedRequestError)) return 'You rejected the request in your wallet.';
    if (error instanceof WaitForTransactionReceiptTimeoutError) {
      return 'The transaction was sent but not mined after 2 minutes. Check it in your wallet or the explorer before retrying.';
    }
    const revert = error.walk((e) => e instanceof ContractFunctionRevertedError);
    if (revert instanceof ContractFunctionRevertedError) {
      const reason = revert.reason ?? revert.data?.errorName;
      if (reason && REVERT_MESSAGES[reason]) return REVERT_MESSAGES[reason];
      if (reason) return `The transaction reverted: ${reason}.`;
    }
    return error.shortMessage;
  }
  if (error instanceof Error) return error.message;
  return 'Something went wrong. Try again.';
}
