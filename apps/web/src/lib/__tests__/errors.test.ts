import { ContractFunctionRevertedError, UserRejectedRequestError } from 'viem';
import { leverageStrategyAbi } from '@vault-strategy/contracts';
import { describe, expect, it } from 'vitest';
import { errorMessage } from '../errors';

describe('errorMessage', () => {
  it('explains a rejected wallet request', () => {
    expect(errorMessage(new UserRejectedRequestError(new Error('denied')))).toBe('You rejected the request in your wallet.');
  });

  it('maps known revert reasons to guidance', () => {
    const err = new ContractFunctionRevertedError({
      abi: leverageStrategyAbi,
      functionName: 'withdrawFromAave',
      message: 'MUST_REPAY_DEBT_FIRST',
    });
    expect(errorMessage(err)).toBe('Repay the vault’s debt before withdrawing from Aave.');
  });

  it('falls back to plain messages', () => {
    expect(errorMessage(new Error('boom'))).toBe('boom');
    expect(errorMessage('weird')).toBe('Something went wrong. Try again.');
  });
});
