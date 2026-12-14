#!/usr/bin/env node
// Moves the demo oracle into a market scenario on the local chain (script/SetOracle.s.sol).
//
//   pnpm oracle bearish     # strong-bullish | bullish | neutral | bearish | strong-bearish
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const SCENARIOS = ['strong-bullish', 'bullish', 'neutral', 'bearish', 'strong-bearish'];
const [scenario, rpc = 'localhost'] = process.argv.slice(2);
if (!SCENARIOS.includes(scenario)) {
  console.error(`Usage: set-oracle.mjs <${SCENARIOS.join('|')}> [rpc-url]`);
  process.exit(1);
}

// Anvil account #0 deployed the oracle, so it is the owner. Local chain only.
const key = '0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80';
const res = spawnSync(
  'forge',
  ['script', 'script/SetOracle.s.sol:SetOracleScript', '--sig', 'run(string)', scenario, '--rpc-url', rpc, '--private-key', key, '--broadcast'],
  { cwd: root, stdio: 'inherit' },
);
process.exit(res.status ?? 1);
