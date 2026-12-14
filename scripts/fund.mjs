// Gives a local Anvil account ETH for gas and test vBTC, so you can use your own wallet account instead of
// Anvil's public test keys (which some wallets refuse to sign for). Local chain only.
//
//   pnpm chain:fund <address>                      # 100 ETH + 10 vBTC
//   pnpm chain:fund <address> --eth 5 --vbtc 2.5
//   pnpm chain:fund <address> --vbtc-address 0x…   # if VaultBTC isn't at the recorded/default address
import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const rpc = process.env.RPC_URL ?? 'http://127.0.0.1:8545';
// Where Deploy.s.sol puts VaultBTC on a fresh Anvil chain (account #0, nonce 0).
const DEFAULT_VBTC = '0x5FbDB2315678afecb367f032d93F642f64180aa3';
const isAddress = (a) => /^0x[0-9a-fA-F]{40}$/.test(a ?? '');

const [target, ...rest] = process.argv.slice(2);
const flags = {};
for (let i = 0; i < rest.length; i += 2) flags[rest[i]?.replace(/^--/, '')] = rest[i + 1];

function usage(message) {
  if (message) console.error(message);
  console.error('Usage: pnpm chain:fund <address> [--eth <amount>] [--vbtc <amount>] [--vbtc-address <address>]');
  process.exit(1);
}

/** Decimal string → integer units, without float rounding. */
function toUnits(value, decimals, name) {
  if (!/^\d+(\.\d+)?$/.test(value)) usage(`--${name} must be a non-negative number, got "${value}".`);
  const [whole, fraction = ''] = value.split('.');
  if (fraction.length > decimals) usage(`--${name} has more than ${decimals} decimals.`);
  return BigInt(whole) * 10n ** BigInt(decimals) + BigInt(fraction.padEnd(decimals, '0'));
}

if (!isAddress(target)) usage(target ? `"${target}" is not an address.` : 'Pass the address to fund.');
const eth = toUnits(flags.eth ?? '100', 18, 'eth');
const vbtc = toUnits(flags.vbtc ?? '10', 8, 'vbtc');
if (flags['vbtc-address'] !== undefined && !isAddress(flags['vbtc-address'])) usage('--vbtc-address is not an address.');

async function call(method, params = []) {
  let res;
  try {
    res = await fetch(rpc, {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }),
    });
  } catch {
    console.error(`No chain at ${rpc}. Start it with \`pnpm local\` (or \`anvil\`).`);
    process.exit(1);
  }
  const body = await res.json();
  if (body.error) throw new Error(`${method}: ${body.error.message}`);
  return body.result;
}

const hasCode = async (address) => (await call('eth_getCode', [address, 'latest'])) !== '0x';
const pad = (hex) => hex.replace(/^0x/, '').padStart(64, '0');

const chainId = Number(await call('eth_chainId'));
if (chainId !== 31337) {
  console.error(`Refusing to fund on chain ${chainId}; this is for the local Anvil chain only.`);
  process.exit(1);
}

// VaultBTC: explicit flag, else the local deployment record if it's live on this chain, else the default.
let token = flags['vbtc-address'];
if (!token) {
  const record = join(root, 'packages/contracts/deployments/31337.json');
  const recorded = existsSync(record) ? JSON.parse(readFileSync(record, 'utf8')).vaultBTC : undefined;
  token = isAddress(recorded) && (await hasCode(recorded)) ? recorded : DEFAULT_VBTC;
}

// Check everything before changing anything, so a failed run leaves the chain as it was.
if (vbtc > 0n && !(await hasCode(token))) {
  console.error(`No VaultBTC contract at ${token}. Deploy first (\`pnpm local\`) or pass --vbtc-address.`);
  process.exit(1);
}

await call('anvil_setBalance', [target, `0x${eth.toString(16)}`]);
console.log(`Set ETH balance of ${target} to ${flags.eth ?? '100'} ETH.`);

if (vbtc > 0n) {
  // mint is owner-only: impersonate the token owner (the deployer) for one transaction.
  const owner = `0x${(await call('eth_call', [{ to: token, data: '0x8da5cb5b' }, 'latest'])).slice(-40)}`;
  await call('anvil_impersonateAccount', [owner]);
  try {
    const data = `0x40c10f19${pad(target)}${pad(vbtc.toString(16))}`; // mint(address,uint256)
    const hash = await call('eth_sendTransaction', [{ from: owner, to: token, data }]);
    let receipt;
    for (let i = 0; i < 50 && !receipt; i++) {
      receipt = await call('eth_getTransactionReceipt', [hash]);
      if (!receipt) await new Promise((r) => setTimeout(r, 100));
    }
    if (receipt?.status !== '0x1') throw new Error(`mint transaction ${hash} failed`);
  } finally {
    await call('anvil_stopImpersonatingAccount', [owner]);
  }
  console.log(`Minted ${flags.vbtc ?? '10'} vBTC to ${target} (VaultBTC ${token}).`);
}
