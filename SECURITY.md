# Security

Vault Strategy holds user funds in smart contracts, so security reports get priority.

## Reporting a vulnerability

Please **do not open a public issue**. Report privately through
[GitHub security advisories](https://github.com/arifintahu/vault-strategy/security/advisories/new)
with a description, the affected contract or file, and steps or a test that reproduces it.
You should get a reply within a few days.

## Status

- A demo: it runs on a local chain and can be deployed to testnets. There is no mainnet deployment and no real
  value at stake.
- Not audited by a third party. The internal review, its findings and fixes are in
  [docs/audits/2026-12-14-security-review.md](docs/audits/2026-12-14-security-review.md), with regression tests in
  `packages/contracts/test/audit/`.
- The work that must happen before mainnet is listed in the README under
  [Before mainnet](README.md#before-mainnet).
