# @vault-strategy/contracts

Foundry project for the Vault Strategy contracts, plus the TypeScript package the web app imports
(typed ABIs and deployment records).

```bash
forge build --sizes
forge test -vv
pnpm abi                         # regenerate ts/abi.ts after an interface change
pnpm deploy:local                # Anvil on :8545
pnpm oracle bearish              # set the local oracle scenario
```

- `src/`: contracts. `test/`: unit, fuzz and lifecycle tests. `script/`: `Deploy.s.sol`, `SetOracle.s.sol`.
- `deployments/<chainId>.json` is written by `Deploy.s.sol`; local (31337) records are git-ignored.
- Exports: `vaultBtcAbi`, `mockAaveAbi`, `oracleEmaAbi`, `leverageStrategyAbi`, `strategyFactoryAbi`,
  `deployments`, `getDeployment(chainId)`, `RiskTier`.

See [docs/DEVELOPMENT.md](../../docs/DEVELOPMENT.md).
