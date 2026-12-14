import { getAddress, type Address } from 'viem';
import {
  getDeployment,
  leverageStrategyAbi,
  mockAaveAbi,
  oracleEmaAbi,
  strategyFactoryAbi,
  vaultBtcAbi,
} from '@vault-strategy/contracts';
import { CHAIN_ID } from './chain';

/** Addresses Deploy.s.sol produces on a fresh Anvil chain (account #0, nonces 0-3). */
const LOCAL = {
  vaultBTC: '0x5FbDB2315678afecb367f032d93F642f64180aa3',
  oracleEMA: '0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512',
  mockAave: '0x9fE46736679d2D9a65F0992F2272dE9f3c7fa6e0',
  strategyFactory: '0xCf7Ed3AccA5a467e9e704C703E8D87F634fB0Fc9',
} as const;

const deployment = getDeployment(CHAIN_ID) ?? (CHAIN_ID === 31337 ? LOCAL : undefined);

function resolve(envValue: string | undefined, fallback: string | undefined, name: string): Address {
  const value = envValue || fallback;
  if (!value) throw new Error(`No ${name} address for chain ${CHAIN_ID}. Set it in apps/web/.env.local.`);
  return getAddress(value);
}

export const addresses = {
  vaultBTC: resolve(import.meta.env.VITE_VAULT_BTC_ADDRESS, deployment?.vaultBTC, 'VaultBTC'),
  mockAave: resolve(import.meta.env.VITE_MOCK_AAVE_ADDRESS, deployment?.mockAave, 'MockAave'),
  oracleEMA: resolve(import.meta.env.VITE_ORACLE_EMA_ADDRESS, deployment?.oracleEMA, 'OracleEMA'),
  strategyFactory: resolve(import.meta.env.VITE_STRATEGY_FACTORY_ADDRESS, deployment?.strategyFactory, 'StrategyFactory'),
};

export const vaultBtc = { address: addresses.vaultBTC, abi: vaultBtcAbi, chainId: CHAIN_ID } as const;
export const oracle = { address: addresses.oracleEMA, abi: oracleEmaAbi, chainId: CHAIN_ID } as const;
export const factory = { address: addresses.strategyFactory, abi: strategyFactoryAbi, chainId: CHAIN_ID } as const;
export const aave = { address: addresses.mockAave, abi: mockAaveAbi, chainId: CHAIN_ID } as const;

export function strategyAt(address: Address) {
  return { address, abi: leverageStrategyAbi, chainId: CHAIN_ID } as const;
}
