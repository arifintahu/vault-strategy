# CLAUDE.md

Architecture and coding standards for Vault Strategy. Setup, commands and deployment are in [README.md](README.md);
deeper docs are in [docs/](docs).

## Architecture

```
 Wallet ──► apps/web (Vite + React) ──reads/writes──► StrategyFactory ─creates─► LeverageStrategy (one per vault)
                                                                                  │  supply / borrow / repay
                                                       OracleEMA ◄──signal───────┤──────────► MockAave
 packages/contracts ─► typed ABIs + deployments ─► apps/web                       └── holds ► VaultBTC
```

- `packages/contracts` is the single source of truth for ABIs (`ts/abi.ts`, generated) and deployed addresses
  (`deployments/<chainId>.json`, committed for testnets). The web app imports `@vault-strategy/contracts`; it never
  hand-copies ABIs or addresses. `VITE_*_ADDRESS` env vars only override.
- The app targets one chain (`VITE_CHAIN_ID`). Every write passes `chainId`.
- All state comes from the chain; there is no backend.

### Contracts (`packages/contracts/src`)

| Contract | Role |
|---|---|
| `StrategyFactory.sol` | `createVault(risk)` deploys a `LeverageStrategy` owned by the caller; `getVaultsByOwner`. |
| `LeverageStrategy.sol` | Vault accounting: `vaultBalance` (idle), `suppliedToAave`, `borrowedFromAave` (USD, 8 dp), `btcPosition`, `targetLeverageBps`. Owner-only deposit/withdraw/withdrawFromAave/repayDebt/setRisk; public `rebalance` and `supplyToAave`. |
| `OracleEMA.sol` | Owner-set price + EMA20/50/200; `getSignal()` in [-2, 2]. |
| `MockAave.sol` | Demo lending pool: 75% LTV, 80% liquidation threshold. |
| `VaultBTC.sol` | 8-decimal test token, faucet 10 vBTC / 24h. |

Rules every contract change must keep:
- Units: token amounts and prices use 8 decimals; leverage is bps (10_000 = 1.0x).
- `targetLeverageBps` stays within [10_000, tier max]; rebalances move it one step with the signal.
- A vault's `suppliedToAave` / `borrowedFromAave` equal `MockAave.supplied/borrowed(vault)` (fuzz-tested).
- Collateral cannot leave Aave while the vault has debt.
- These are demo contracts with known gaps (README "Before mainnet"). Do not change economics or access control
  without a spec; fix them deliberately, with tests.

### Web (`apps/web/src`)

- `lib/`: pure logic (format, `parseAmount`, rebalance preview, error mapping), unit tested with Vitest.
- `hooks/`: all chain access (wagmi + TanStack Query). `useTx` runs ordered writes, waits for receipts,
  invalidates queries and toasts the result.
- `components/`: feature components; `components/ui/` holds primitives (`Sheet` = native `<dialog>`, `Toast`).
- Amounts: parse input strings with `parseUnits`; never round-trip through `number`. Use `bigint` in logic and
  convert only for display.
- Design tokens live in `index.css` `@theme`; see [docs/DESIGN.md](docs/DESIGN.md). Use tokens, not raw hex.

## Coding standards

### General
- TypeScript strict, ESM, `@/*` → `apps/web/src/*`. Match the patterns of the package you touch; keep diffs surgical.
- Conventional Commits; branch names `<type>/<slug>`.

### Solidity
- Solidity 0.8.39, `evm_version = cancun`, `forge fmt` (config in `foundry.toml`).
- Checks-effects-interactions; prefer audited libraries over custom math or auth.
- Every change to fund-moving logic needs unit tests plus fuzz tests for math or bounds. Assert string reverts
  with `vm.expectRevert(bytes("REASON"))`.
- After changing a contract interface, run `pnpm --filter @vault-strategy/contracts abi` and commit `ts/abi.ts`.

### TypeScript / React
- No `any`; narrow `unknown` errors (see `lib/errors.ts`).
- No `setState` inside `useEffect` bodies (enforced by `eslint-plugin-react-hooks`).
- Accessible UI: visible labels, roles/`aria-*`, keyboard support, 44px touch targets, colour never the only signal.
- Mobile first; check 375px and `lg` layouts.

### Tooling
- pnpm only (version pinned). Install-script permissions live in `pnpm-workspace.yaml`.
- Turborepo tasks: `build`, `dev`, `lint`, `typecheck`, `test`, `format`.
- Done means `pnpm lint`, `pnpm typecheck`, `pnpm test` and `pnpm build` all pass.
