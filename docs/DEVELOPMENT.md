# Development Guide

Setup and everyday commands are in the [README](../README.md). This page covers the toolchain, conventions
and how the pieces fit while you change them.

## Toolchain

| Area | Tool |
|---|---|
| Package manager | pnpm 12 (pinned in `package.json#packageManager`) |
| Task runner | Turborepo (`build`, `dev`, `lint`, `typecheck`, `test`, `format`) |
| Contracts | Foundry 1.7 (forge, cast, anvil), Solidity 0.8.39, `evm_version = cancun` |
| Web app | Vite 8, React 19, TypeScript 6, Tailwind CSS 4, wagmi 2 + viem 2, RainbowKit 2 |
| Tests | Forge (unit, fuzz, lifecycle) and Vitest (pure app logic) |
| Local chain | Docker Compose: Anvil, deployer, web app, [Xylem](https://github.com/arifintahu/xylem) explorer |

Version holds: `typescript` stays on 6.0.x until typescript-eslint supports 6.1+, and `wagmi` stays on 2.x
until RainbowKit supports wagmi 3.

## Contracts (`packages/contracts`)

```bash
cd packages/contracts
forge build --sizes
forge test -vv                  # FOUNDRY_PROFILE=ci raises fuzz runs to 5000
forge fmt                       # config in foundry.toml
pnpm abi                        # forge build + regenerate ts/abi.ts (commit it)
```

- `test/Base.t.sol` deploys the full system with a bullish oracle (price 60k > EMA20 59k > EMA50 58k > EMA200 55k)
  and funds `user1`/`user2`. Use `_fundedVault` for a vault that has deposited and supplied.
- Revert reasons are strings (`require(..., "ZERO")`); assert them with `vm.expectRevert(bytes("ZERO"))`.
- All amounts and prices use 8 decimals. Leverage is in basis points: 10_000 = 1.0x.
- After changing a contract interface run `pnpm abi`; CI fails if `ts/abi.ts` is stale.
- Leverage increases are rate-limited: use the `_rebalance(s)` helper (warps one hour) when a test steps up more
  than once, and refresh the oracle (`_setBullish()`) if a test runs past a day.
- `test/audit/` holds regression tests for the security review findings (see `docs/audits/`).

### Scripts

| Script | Purpose |
|---|---|
| `script/Deploy.s.sol` | Deploy all contracts, mint 10 vBTC to the deployer, write `deployments/<chainId>.json` (and `31337.env` locally) |
| `script/SetOracle.s.sol` | Set the oracle to a scenario: `strong-bullish`, `bullish`, `neutral`, `bearish`, `strong-bearish` |
| `scripts/deploy.mjs` | Wrapper used by `pnpm contracts:deploy <local\|sepolia>` (keystore signer, verification) |
| `scripts/set-oracle.mjs` | Wrapper used by `pnpm oracle <scenario>` against the local chain |
| `scripts/export-abi.mjs` / `export-deployments.mjs` | Regenerate `ts/abi.ts` / `ts/deployments.ts` |
| `scripts/skip-time.mjs` (root) | `pnpm chain:skip [1h]`: advance the local Anvil clock past the 1-hour leverage cooldown |
| `scripts/fund.mjs` (root) | `pnpm chain:fund <address> [--eth 100] [--vbtc 10]`: give a local account gas and vBTC (impersonates the token owner) |

Inspect a vault from the terminal with `cast`:

```bash
cast call <vault> "getVaultState()(uint256,uint256,uint256,uint256,uint256,uint256,uint256,uint8)" --rpc-url localhost
cast call 0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512 "getSignal()(int8)" --rpc-url localhost   # OracleEMA
```

## Web app (`apps/web`)

```bash
pnpm --filter @vault-strategy/web dev        # http://localhost:3000, needs a chain on :8545
pnpm --filter @vault-strategy/web test
```

- `src/lib/` holds pure logic (formatting, amount parsing, rebalance preview, error messages) with Vitest tests.
- `src/hooks/` is the only place that reads the chain (wagmi + TanStack Query). `useTx` runs multi-step writes
  (approve → deposit), waits for receipts, refreshes reads and shows toasts.
- Amounts are parsed with `parseUnits` from the input string, never through a float.
- Contract addresses resolve in order: `VITE_*_ADDRESS` env vars, the committed deployment for `VITE_CHAIN_ID`,
  then the deterministic Anvil addresses on 31337.
- Design tokens live in `src/index.css` (`@theme`). See [DESIGN.md](DESIGN.md).
- To pick up web changes in the running stack, rebuild only the web container:
  `docker compose up -d --build --no-deps web`. Without `--no-deps`, Compose re-runs the one-shot deployer, which
  deploys a second set of contracts on the same chain and points the app at them (existing vaults seem to vanish).

## Conventions

- Conventional Commits (`type(scope): subject`), branches named `<type>/<slug>`.
- Done means `pnpm lint`, `pnpm typecheck`, `pnpm test` and `pnpm build` pass (contract lint/tests need Foundry).
