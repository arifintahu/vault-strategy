<div align="center">

<img src="docs/images/logo.svg" alt="Vault Strategy logo" width="96" height="96" />

# Vault Strategy

**Per-user BTC vaults that lever up in uptrends and pay down debt in downtrends**

[Run locally](#run-locally) | [Deploy to a testnet](#deploy-to-a-testnet) | [Development](docs/DEVELOPMENT.md) | [Security](SECURITY.md) | [Architecture](CLAUDE.md)

[![CI](https://github.com/arifintahu/vault-strategy/actions/workflows/ci.yml/badge.svg)](https://github.com/arifintahu/vault-strategy/actions/workflows/ci.yml) [![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE) ![Status: demo](https://img.shields.io/badge/status-demo-orange)

</div>

**Vault Strategy** is an open source, rule-based leverage manager for Bitcoin holders. Each user opens an
isolated vault, supplies vBTC to a lending pool as collateral, and lets moving averages decide the leverage:
when the price is above its 20- and 50-day averages a rebalance borrows to buy more BTC, and when it falls below
them it sells and repays. Leverage stays between 1.0x and the cap of the vault's risk tier (1.1x, 1.3x or 1.5x).
It ships with the contracts, a web app and a block explorer, and runs on your laptop with one command.

<div align="center">
  <img src="docs/images/dashboard.png" alt="Vault Strategy app: the BTC oracle price of $60,000 in a strong uptrend, with a trend ladder placing the price above its 200-, 50- and 20-day averages; a high-risk vault worth 6.00 vBTC net at 1.20x leverage with $72,000 debt and health factor 4.00; a medium-risk vault worth 3.00 vBTC at 1.00x with no debt; and a form to open another vault" width="860" />
</div>

## Why Vault Strategy?

Vault Strategy is for you if you are...

- 🏗️ building a BTCfi or vault demo and want a working leverage loop, not a slide
- 📚 learning how a trend-following leverage strategy behaves across up and down markets
- 🧪 testing a keeper, bot or wallet against per-user vault contracts on a local chain
- 🔒 wanting small, readable contracts with the security review and regression tests next to them
- ⚡ tired of wiring a chain, contracts, an explorer and a UI together by hand

## Features

- ✅ One isolated vault contract per user, created by a factory and owned by the user's wallet
- ✅ Three risk tiers: Low (up to 1.1x), Medium (up to 1.3x), High (up to 1.5x)
- ✅ Signals from 20/50/200-day moving averages, shown as a trend ladder in the app
- ✅ Rebalances step leverage up once per hour at most; steps down are never delayed
- ✅ Lever-up refuses to go below a 1.5 health factor; a vault back at 1.0x carries no debt
- ✅ Repay by selling vBTC, capped at exactly what clears the debt
- ✅ Oracle guards: prices older than a day are rejected, and one update can't move the price more than 20%
- ✅ Net value after debt and health factor on every vault card
- ✅ Testnet faucet in the app (10 vBTC per wallet per day)
- ✅ One-command local stack: Anvil chain, deployed contracts, web app and the [Xylem](https://github.com/arifintahu/xylem) explorer
- ✅ Unit, fuzz and audit regression tests; CI on every pull request

## Technology stack

Vault Strategy is a [pnpm](https://pnpm.io) workspace orchestrated by [Turborepo](https://turborepo.com).

### Contracts

[Solidity](https://soliditylang.org) 0.8.39 built and tested with [Foundry](https://getfoundry.sh). The
package also exports typed ABIs and deployment records (`@vault-strategy/contracts`) so the app never copies ABIs
by hand.

### Frontend

[Vite](https://vite.dev) 8, [React](https://react.dev) 19 and [TypeScript](https://www.typescriptlang.org) 6,
styled with [Tailwind CSS](https://tailwindcss.com) 4. Chain access through [wagmi](https://wagmi.sh) and
[viem](https://viem.sh), wallets through [RainbowKit](https://rainbowkit.com). Mobile first: management opens as
a bottom sheet on phones and a side drawer on desktop.

### Local infrastructure

[Docker Compose](https://docs.docker.com/compose/) runs [Anvil](https://getfoundry.sh/anvil/overview), a
one-shot deployer, the web app and the [Xylem](https://github.com/arifintahu/xylem) block explorer, which names
the deployed contracts and decodes their calls from the Foundry build output.

## Run locally

Requirements: Node 22+, pnpm (Corepack or `npm i -g pnpm`) and Docker. Foundry is only needed to run the contract
tests on your machine.

```bash
git clone --recursive https://github.com/arifintahu/vault-strategy.git
cd vault-strategy
pnpm install
pnpm local          # builds and starts the stack, then waits until it answers
```

| Service | URL |
|---|---|
| Web app | http://localhost:3000 |
| Explorer (Xylem) | http://localhost:3001 |
| Anvil RPC | http://localhost:8545 (chain id 31337) |

Add the network above to your wallet, then give one of your own accounts gas and test vBTC:

```bash
pnpm chain:fund 0xYourAddress   # 100 ETH + 10 vBTC; --eth / --vbtc to change the amounts
```

The in-app faucet gives any funded account another 10 vBTC a day. Prefer your own account to Anvil's public test
keys: some wallets (OKX among them) refuse to sign for those addresses.

Move the market and the clock to watch rebalances:

```bash
pnpm oracle bearish   # strong-bullish | bullish | neutral | bearish | strong-bearish
pnpm chain:skip       # +1 hour on the local chain, past the leverage cooldown
```

Prices older than 24 hours are rejected, so run `pnpm oracle <scenario>` again after skipping a day.
`pnpm local:logs` follows the logs and `pnpm local:down` stops the stack and wipes the chain. `make up`,
`make down` and `make logs` wrap the same commands.

> [!TIP]
> `pnpm local:down` wipes the chain, but your wallet remembers the nonces it used. On a fresh chain its next
> transaction can't be mined, and the app says so. Clear the account's activity in your wallet (MetaMask:
> Settings → Advanced → Clear activity tab data) after each restart, then run `pnpm chain:fund <address>` again:
> the new chain starts with empty balances.

<details>
<summary>Without Docker</summary>

```bash
anvil                                              # terminal 1
pnpm --filter @vault-strategy/contracts deploy:local
pnpm dev                                           # web app on http://localhost:3000
```

</details>

## Deploy to a testnet

Ethereum Sepolia is configured. Contracts are verified on Etherscan when a key is set.

```bash
cd packages/contracts
cp .env.example .env                                   # set ETHERSCAN_API_KEY, optionally SEPOLIA_RPC_URL
cast wallet import vault-deployer --interactive        # keystore signer, never a raw key in .env
pnpm contracts:deploy sepolia --dry-run                # simulate
pnpm contracts:deploy sepolia                          # broadcast + verify, writes deployments/11155111.json
```

Commit `packages/contracts/deployments/` and `ts/deployments.ts`, then build the web app for that chain.

The deployer owns the oracle. Keep it fresh: vaults stop rebalancing and repaying once the price is a day old.

### Web app environment variables

Set in `apps/web/.env.local` (see `apps/web/.env.example`).

| Variable | Default | Purpose |
|---|---|---|
| `VITE_CHAIN_ID` | `31337` | Chain the app targets; every write is pinned to it |
| `VITE_CHAIN_NAME` | `Anvil (local)` | Network name shown in the wallet |
| `VITE_RPC_URL` | `http://127.0.0.1:8545` | RPC endpoint for reads |
| `VITE_BLOCK_EXPLORER_URL` | none | Explorer for address and transaction links |
| `VITE_WALLETCONNECT_PROJECT_ID` | none | [Reown](https://cloud.reown.com) project id for WalletConnect; browser-extension wallets work without it |
| `VITE_*_ADDRESS` | deployment record | Override the committed contract addresses |

## How it works

- **Open a vault:** the factory deploys a `LeverageStrategy` owned by your wallet, with the risk tier you chose.
- **Deposit and supply:** vBTC lands as idle balance, then you supply it to the lending pool as collateral.
- **Rebalance:** anyone (a keeper) can call it. On an uptrend it borrows stablecoin and buys BTC, raising target
  leverage one step (at most once an hour, and only while the health factor stays at or above 1.5). On a
  downtrend it sells BTC and repays, one step down; at 1.0x it clears any remaining debt.
- **Repay and withdraw:** you can repay by selling vBTC at the oracle price (never more than the debt needs),
  move collateral back once the debt is zero, and withdraw idle balance to your wallet.
- **Oracle:** an owner-set price with 20/50/200-day averages. Signal: price above all three is a strong uptrend,
  above the 20- and 50-day an uptrend, below them a downtrend.

<div align="center">
  <img src="docs/images/manage-vault.png" alt="Manage vault drawer for a high-risk vault: idle 0.00, 6.00 vBTC in Aave, $72,000 debt and health factor 4.00; buttons to deposit, supply, rebalance, repay debt, unsupply and withdraw; and a rebalance preview for a strong uptrend that moves target leverage from 1.20x to 1.30x" width="860" />
</div>

| Contract | Role |
|---|---|
| `StrategyFactory` | Deploys vaults and registers them with the lending pool |
| `LeverageStrategy` | The vault: idle balance, collateral, debt, BTC position and target leverage |
| `OracleEMA` | Price and moving averages; each update moves the price at most 20% |
| `MockAave` | Demo lending pool: 75% LTV, 80% liquidation threshold, priced by the oracle |
| `VaultBTC` | 8-decimal test token with a rate-limited faucet |

More in [docs/PRODUCT.md](docs/PRODUCT.md) and [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Security

Vault Strategy is **not audited by a third party**. An internal review on 2026-12-14 found 2 critical, 4 high
and 5 medium issues; all are fixed, with regression tests in `packages/contracts/test/audit/`. Findings and fixes
are in [docs/audits/2026-12-14-security-review.md](docs/audits/2026-12-14-security-review.md). Report
vulnerabilities as described in [SECURITY.md](SECURITY.md).

### Before mainnet

Acceptable for a demo, required before real funds:

1. Replace the mocks: vBTC with a real BTC bridge token, `MockAave` with Aave or Spark, and the simulated swaps
   with a DEX adapter that enforces slippage bounds. Today, bought BTC is tracked in the position but no tokens
   arrive.
2. Replace the owner-set oracle with Chainlink (or similar) feeds. The 20% step and staleness check limit a bad
   key, but one key can still walk the price over several updates.
3. Add liquidations and an emergency pause; nothing closes a position below the liquidation threshold today.
4. Run keepers so deleveraging happens promptly in a downtrend.
5. An independent third-party audit.

## Development

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for the workspace layout, commands and tests, and
[docs/DESIGN.md](docs/DESIGN.md) for the app's design language.

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first, and report security issues privately
as described in [SECURITY.md](SECURITY.md).

## License

© Vault Strategy contributors. Licensed under the [MIT License](LICENSE).
