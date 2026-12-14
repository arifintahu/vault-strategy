import { useBlock } from 'wagmi';

/** Latest block timestamp in seconds. Chain time, not wall-clock time (they differ after `pnpm chain:skip`). */
export function useChainTime(): number | undefined {
  const { data } = useBlock({ query: { refetchInterval: 8_000 } });
  return data ? Number(data.timestamp) : undefined;
}
