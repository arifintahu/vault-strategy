export type Address = `0x${string}`;

/** Shape of deployments/<chainId>.json written by script/Deploy.s.sol. */
export interface Deployment {
  network: string;
  chainId: number;
  startBlock: number;
  deployer: Address;
  vaultBTC: Address;
  mockAave: Address;
  oracleEMA: Address;
  strategyFactory: Address;
}

/** Vault risk tier, matching `LeverageStrategy.Risk`. */
export const RiskTier = { Low: 0, Medium: 1, High: 2 } as const;
export type RiskTier = (typeof RiskTier)[keyof typeof RiskTier];
