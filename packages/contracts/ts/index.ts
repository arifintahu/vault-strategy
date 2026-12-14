export * from './abi.js';
export * from './types.js';
export { deployments } from './deployments.js';

import { deployments } from './deployments.js';
import type { Deployment } from './types.js';

/** Committed deployment record for a chain, if Vault Strategy is deployed there. */
export function getDeployment(chainId: number): Deployment | undefined {
  return deployments[chainId];
}
