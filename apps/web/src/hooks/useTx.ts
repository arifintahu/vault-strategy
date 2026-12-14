import { useState } from 'react';
import { useQueryClient } from '@tanstack/react-query';
import type { Hash } from 'viem';
import { usePublicClient, useWriteContract } from 'wagmi';
import { errorMessage } from '@/lib/errors';
import { waitForReceipt } from '@/lib/txWatch';
import { useToast } from '@/components/ui/Toast';

type WriteArgs = Parameters<ReturnType<typeof useWriteContract>['writeContractAsync']>[0];

export interface TxStep {
  /** Shown while the step is pending, e.g. "Approve vBTC". */
  label: string;
  request: WriteArgs;
}

/**
 * Sends one or more contract writes in order, waiting for each receipt. Reports progress through
 * `pendingStep`, refreshes every chain read on success, and toasts the outcome.
 */
export function useTx() {
  const { writeContractAsync } = useWriteContract();
  const publicClient = usePublicClient();
  const queryClient = useQueryClient();
  const toast = useToast();
  const [pendingStep, setPendingStep] = useState<{ index: number; total: number; label: string } | null>(null);

  async function run(steps: TxStep[], successMessage: string): Promise<boolean> {
    let lastHash: Hash | undefined;
    if (!publicClient) {
      toast.push({ tone: 'error', message: 'No connection to the network. Check your wallet’s network and try again.' });
      return false;
    }
    try {
      for (const [index, step] of steps.entries()) {
        setPendingStep({ index, total: steps.length, label: step.label });
        lastHash = await writeContractAsync(step.request);
        const receipt = await waitForReceipt(publicClient, lastHash);
        if (receipt.status !== 'success') throw new Error(`${step.label} reverted.`);
      }
      toast.push({ tone: 'success', message: successMessage, txHash: lastHash });
      return true;
    } catch (error) {
      toast.push({ tone: 'error', message: errorMessage(error) });
      return false;
    } finally {
      setPendingStep(null);
      await queryClient.invalidateQueries();
    }
  }

  return { run, pendingStep, isPending: pendingStep !== null };
}
