import { useReadContracts } from 'wagmi';
import { oracle } from '@/lib/contracts';

export interface OracleData {
  price: bigint;
  ema20: bigint;
  ema50: bigint;
  ema200: bigint;
  signal: number;
  lastUpdate: number;
}

export function useOracle() {
  const query = useReadContracts({
    contracts: [
      { ...oracle, functionName: 'get' },
      { ...oracle, functionName: 'getSignal' },
      { ...oracle, functionName: 'lastUpdate' },
    ],
    allowFailure: false,
  });

  const data: OracleData | undefined = query.data && {
    price: BigInt(query.data[0][0]),
    ema20: BigInt(query.data[0][1]),
    ema50: BigInt(query.data[0][2]),
    ema200: BigInt(query.data[0][3]),
    signal: Number(query.data[1]),
    lastUpdate: Number(query.data[2]),
  };

  return { data, isLoading: query.isLoading, error: query.error, refetch: query.refetch };
}
