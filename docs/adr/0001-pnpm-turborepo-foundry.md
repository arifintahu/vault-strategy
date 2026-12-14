# ADR 0001: pnpm + Turborepo monorepo, Foundry contracts, Vite web app

## Context

The repo was an npm-workspaces pair (`vault-contracts` on Hardhat 2 with TypeScript tests, `frontend` on Vite with
ethers and hand-copied ABI JSON). Docs lived in `.kiro/`. There was no one-command local environment, and the
frontend's ABIs and addresses could drift from the contracts.

## Decision

- pnpm workspaces + Turborepo, matching the QuickLend layout: `apps/web`, `packages/contracts`, `docs/`.
- Contracts move to Foundry: Solidity tests (unit, fuzz, lifecycle), `forge script` deployment and a keystore
  signer. Contract logic is unchanged; files were only reformatted with `forge fmt`.
- `@vault-strategy/contracts` exports typed ABIs (generated from Foundry artifacts) and deployment records. The
  web app imports them instead of copying JSON.
- The web app stays on Vite (a client-only dApp gains nothing from SSR), moves from ethers to wagmi/viem only,
  and is redesigned with Tailwind 4.
- `docker compose` runs Anvil, a one-shot deployer, the web app and the Xylem explorer.

## Consequences

- One command (`pnpm local`) gives a working chain, contracts, app and explorer.
- CI runs Foundry and the web app in separate jobs and fails if `ts/abi.ts` is stale.
- The Hardhat helper scripts (`simulate`, `query-state`, `supply-aave`, …) were dropped: their flows are covered by
  `test/LeverageStrategy.t.sol`, `pnpm oracle <scenario>` and `cast`.
