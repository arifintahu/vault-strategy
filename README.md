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

Move the market to try rebalances:

```bash
pnpm oracle bearish   # strong-bullish | bullish | neutral | bearish | strong-bearish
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

## Before mainnet

Known gaps in the demo contracts. They are documented, not fixed, because changing them changes the protocol's
economics:

- `VaultBTC.mint` and `burn` have no access control: anyone can mint, or burn anyone's balance.
  `MockAave.mintStablecoin` is open too.
- `LeverageStrategy.supplyToAave` is not owner-only, so anyone can move a vault's idle balance into Aave.
- Swaps are simulated. BTC "bought" on a rebalance only increases `btcPosition` (no tokens arrive), and vBTC
  "sold" by `repayDebt` stays in the vault contract without being accounted for.
- `MockAave` health checks compare BTC units with USD debt, and `getUserAccountData` ignores price.
- The oracle is owner-set with no staleness or deviation checks, and `rebalance()` is permissionless, so anyone
  can rebalance on a stale price.
- There is no pause, liquidation handling, or slippage protection.

Replacing the mocks with real integrations (Chainlink feeds, Aave/Spark, a DEX adapter) is described in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#extending-to-real-protocols).

## Development

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) and [CLAUDE.md](CLAUDE.md).
