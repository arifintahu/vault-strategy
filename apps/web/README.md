# @vault-strategy/web

Vite + React dApp for Vault Strategy: market signal, vault creation, deposits, Aave supply, rebalancing,
debt repayment and the test faucet.

```bash
cp .env.example .env.local      # optional; defaults target local Anvil
pnpm dev                        # http://localhost:3000
pnpm test && pnpm lint && pnpm typecheck && pnpm build
```

Design language: [docs/DESIGN.md](../../docs/DESIGN.md). Conventions: [CLAUDE.md](../../CLAUDE.md).
