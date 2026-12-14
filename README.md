# Vault Strategy

Per-user BTC vaults that adjust leverage from moving-average signals. Each user opens an isolated vault, supplies
vBTC to a lending pool as collateral, and rebalances: when price is above its 20- and 50-day averages a rebalance
borrows to buy more BTC, and when it is below them it sells and repays. Leverage stays between 1.0x and the tier
maximum (1.1x, 1.3x or 1.5x).

> **Demo protocol.** vBTC, the lending pool (`MockAave`) and the oracle (`OracleEMA`) are test contracts, and swaps
> are simulated. See [Before mainnet](#before-mainnet).

## Repository

```
apps/web/             Vite + React dApp (wagmi, viem, RainbowKit, Tailwind)
packages/contracts/   Foundry contracts, tests, deploy scripts, typed ABIs (@vault-strategy/contracts)
docs/                 Product, architecture, development and design docs, ADRs
docker-compose.yml    Local stack: Anvil, deployer, web app, Xylem explorer
```

## Run locally

Requirements: Node 22+, pnpm (Corepack or `npm i -g pnpm`), Docker. Foundry is needed only to run contract tests
on the host.

```bash
git clone --recursive <repo-url> && cd vault-strategy
pnpm install
pnpm local          # builds and starts the stack, then waits until it answers
```

| Service | URL |
|---|---|
| Web app | http://localhost:3000 |
| Explorer (Xylem) | http://localhost:3001 |
| Anvil RPC | http://localhost:8545 (chain id 31337) |

Import Anvil account #0 (`0xac0974…ff80`, a public test key) into your wallet and add the network above. The deployer
mints it 10 vBTC; any other account can use the in-app faucet (10 vBTC per 24 hours).

Move the market to try rebalances. Leverage steps up at most once an hour, so advance the local clock between
steps:

```bash
pnpm oracle bearish   # strong-bullish | bullish | neutral | bearish | strong-bearish
pnpm chain:skip       # +1 hour on the local chain (prices older than 24h are rejected: re-run pnpm oracle)
```

`pnpm local:logs` follows the logs and `pnpm local:down` stops the stack and wipes the chain. `make up|down|logs`
wrap the same commands.

### Without Docker

```bash
anvil                                         # terminal 1
pnpm --filter @vault-strategy/contracts deploy:local
pnpm dev                                      # web app on http://localhost:3000
```

## Commands

| Command | What it does |
|---|---|
| `pnpm build` | Build the ABI package and the web app |
| `pnpm test` | Forge tests and Vitest |
| `pnpm lint` | `forge fmt --check` and ESLint |
| `pnpm typecheck` | TypeScript across the workspace |
| `pnpm format` | `forge fmt` |
| `pnpm --filter @vault-strategy/contracts abi` | Rebuild contracts and regenerate `ts/abi.ts` |

## Deploy to Sepolia

```bash
cd packages/contracts
cp .env.example .env                                   # set ETHERSCAN_API_KEY, optionally SEPOLIA_RPC_URL
cast wallet import vault-deployer --interactive        # keystore signer
pnpm contracts:deploy sepolia --dry-run                # simulate
pnpm contracts:deploy sepolia                          # broadcast + verify, writes deployments/11155111.json
```

Commit `packages/contracts/deployments/` and `ts/deployments.ts`, then build the web app with
`VITE_CHAIN_ID=11155111`, `VITE_CHAIN_NAME`, `VITE_RPC_URL` and optionally `VITE_BLOCK_EXPLORER_URL` and
`VITE_WALLETCONNECT_PROJECT_ID` (see `apps/web/.env.example`).

## How it works

| Contract | Role |
|---|---|
| `StrategyFactory` | Deploys one `LeverageStrategy` per call, owned by the caller; indexes vaults by owner |
| `LeverageStrategy` | The vault: idle balance, Aave collateral, debt, BTC position, target leverage per risk tier |
| `OracleEMA` | Owner-set price and 20/50/200-day EMAs; `getSignal()` returns -2 … 2 |
| `MockAave` | Supply, withdraw, borrow (75% LTV), repay |
| `VaultBTC` | 8-decimal test token with a rate-limited faucet |

More in [docs/PRODUCT.md](docs/PRODUCT.md) and [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Security

A security review on 2026-12-14 found 2 critical, 4 high and 4 medium issues. All are fixed, with regression tests
in `packages/contracts/test/audit/`. Details: [docs/audits/2026-12-14-security-review.md](docs/audits/2026-12-14-security-review.md).

### Before mainnet

These remain by design in the demo and must be replaced before real value is involved:

- **Mocks.** vBTC, the lending pool and the stablecoin are test contracts. Purchases are simulated: bought BTC is
  tracked in `btcPosition` but no tokens arrive, so the app shows net value as a valuation, not a balance.
- **Oracle trust.** One owner key sets prices. Updates move at most 20% and vaults reject prices older than a day,
  but a compromised key can still walk the price over several updates. Use Chainlink (or similar) feeds.
- **No liquidations or pause.** The 1.5 health-factor floor limits lever-up, but nothing closes a position that
  falls below the liquidation threshold, and there is no emergency pause.
- **Keepers.** `rebalance()` is public. A keeper network (or an owner-set keeper) is needed for timely deleveraging.

Integrating real protocols (Chainlink, Aave/Spark, a DEX adapter with slippage bounds) is described in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#extending-to-real-protocols).

## Development

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) and [CLAUDE.md](CLAUDE.md).
