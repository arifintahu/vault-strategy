// Advances the local Anvil clock so rate-limited actions can be demoed. Local chain only.
//   pnpm chain:skip        # 1 hour (one leverage step)
//   pnpm chain:skip 6h
const arg = process.argv[2] ?? '1h';
const m = arg.match(/^(\d+)([smhd]?)$/);
if (!m) {
  console.error('Usage: skip-time.mjs <seconds | Nm | Nh | Nd>');
  process.exit(1);
}
const seconds = Number(m[1]) * { '': 1, s: 1, m: 60, h: 3600, d: 86400 }[m[2]];
const rpc = process.env.RPC_URL ?? 'http://127.0.0.1:8545';

async function call(method, params = []) {
  const res = await fetch(rpc, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }),
  });
  const body = await res.json();
  if (body.error) throw new Error(body.error.message);
  return body.result;
}

const chainId = Number(await call('eth_chainId'));
if (chainId !== 31337) {
  console.error(`Refusing to change time on chain ${chainId}; this is for the local Anvil chain only.`);
  process.exit(1);
}
await call('evm_increaseTime', [seconds]);
await call('evm_mine');
console.log(`Advanced the local chain by ${seconds}s. Oracle prices older than 24h are rejected: run \`pnpm oracle <scenario>\` to refresh.`);
