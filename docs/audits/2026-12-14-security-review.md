# Security review: 2026-12-14

Scope: `packages/contracts/src` (VaultBTC, MockAave, OracleEMA, LeverageStrategy, StrategyFactory) and the web app's
fund-moving flows (`apps/web`), at commit `cafb028`. Every contract finding was reproduced with a Forge exploit test
before the fix; the same scenarios now live in `packages/contracts/test/audit/SecurityFixes.t.sol`, asserting the
fixed behaviour.

| ID | Severity | Finding | Fix |
|---|---|---|---|
| C-1 | Critical | `VaultBTC.burn(from, value)` had no access control: anyone could burn MockAave's or a vault's vBTC, freezing all collateral. | `burn(value)` burns only the caller's balance. |
| C-2 | Critical | `VaultBTC.mint` and `MockAave.mintStablecoin` were open: unlimited supply, and borrowers could print stablecoin to erase debt. | `mint` is owner-only. Stablecoin mint/spend is restricted to vaults registered by the factory (`MockAave.setFactory`, write-once). |
| N-1 | High | `MockAave.borrow(amount, btcPrice)` trusted a caller-supplied price, so anyone could borrow past the 75% LTV. | MockAave reads the oracle; `borrow(amount)` takes no price. |
| H-1 | High | `repayDebt` removed the whole `btcAmount` from accounting but repaid at most the debt; the surplus (and all sold vBTC) stayed stranded in the vault with no way out. The app's Repay "Max" offered the full balance. | Sells `min(btcAmount, ceil(debt / price))` and burns the sold vBTC. The app caps Max at the BTC needed to clear the debt. |
| H-2 | High | `supplyToAave` was public and `rebalance` had no rate limit: a stranger could lever an owner's idle deposit to the tier max in one block and lock it behind debt. | `supplyToAave` is owner-only. Leverage increases are limited to one per hour; decreases are never delayed. |
| H-3 | High | The oracle owner could post any price, with no staleness check, and anyone could rebalance on it (PoC: a $1k post left $29.5k debt against $5k collateral). | Each update moves the price at most 20%; vaults reject prices older than one day (`STALE_PRICE`). Residual owner trust is documented. |
| M-1 | Medium | MockAave's health check compared BTC units with USD debt, so any partial repay that touched collateral reverted. | Health is valued at the oracle price; `getUserAccountData` and `healthFactorFor` report real values. |
| M-2 | Medium | Deleveraging to 1.0x after a price drop left residual debt while the vault reported 1.00x, locking collateral. | At 1.0x the vault sells collateral to clear the remaining debt; 1.0x implies no debt (fuzz-checked). |
| M-3 | Medium | Simulated purchases inflated `btcPosition`; the app headlined idle + position, ignoring debt. Borrowed stablecoin was never spent, so the books did not balance. | Buys spend the borrowed stablecoin and sales credit it (swap desk). The app headlines net value after debt and labels it a valuation. |
| M-4 | Medium | No liquidation, pause or slippage protection; lever-up ignored position health. | Lever-up requires a health factor ≥ 1.5 after the borrow (`HEALTH_FLOOR`). Liquidation and pause remain a pre-mainnet item. |
| M-5 | Medium | Found after the fixes, by running the full flow in the UI: `repayDebt` sold real collateral while the simulated BTC the debt had bought stayed in `btcPosition`. After a full exit the empty vault still showed a 0.768 BTC position and a 1.10x target, and the owner had paid for that BTC twice. | Repay uses stablecoin credit, then purchased BTC, then idle vBTC, then collateral. When debt reaches zero, leftover purchased BTC is sold into stablecoin credit (which repays future debt first) and the target returns to 1.0x. Invariant, fuzz-checked: no debt ⇒ position == collateral. The app counts credit in net value and in the repay amount. |
| L-1 | Low | vBTC sent directly to a vault was unrecoverable. | Owner-only `skim()` credits it to the idle balance. |
| L-2 | Low | `setRisk` to a lower tier left the target above the new cap. | Reverts with `LEVERAGE_ABOVE_TIER`. |
| L-3 | Low | `getUserAccountData` ignored price. | Fixed with M-1. |
| L-4 | Low | `useTx` assumed a public client (`publicClient!`). | Checks and reports a network error. |
| I-1 | Info | The faucet can be farmed with many addresses. | Accepted: test token only. |

Also changed: `repayDebt` no longer subtracts idle BTC from `btcPosition` (idle balance is not part of the position,
and the old code could underflow).

## Remaining risks

See README "Before mainnet": mock tokens and simulated swaps, single-key oracle (bounded, not removed), no
liquidation or pause, and reliance on keepers for timely deleveraging.
