# Design Language

The app is a control panel for a BTC vault whose leverage follows moving-average trends. The design makes two
things legible at a glance: **where price sits against its averages** and **how levered each vault is**.

## Tokens (`apps/web/src/index.css`)

| Token | Hex | Use |
|---|---|---|
| `paper` | `#E8ECF2` | Page background, cool "vault steel" |
| `surface` / `sunken` | `#FFFFFF` / `#F2F4F8` | Panels / inset stat blocks and tracks |
| `ink` | `#121826` | Text, primary buttons, selected states |
| `steel` | `#4E586C` | Secondary text (≥ 4.5:1 on white and paper) |
| `btc` | `#F7931A` | Bitcoin orange: filled actions and the leverage fill. Always with ink text, never as text |
| `bull` / `bear` | `#0B6B53` / `#B4372E` | Trend states, always paired with an arrow icon and a label |

Type is a single family, **Archivo**. Body at width 100; the `.display` class sets width 118 and weight 700
for figures (price, balances, leverage) so they read like stamped metal. Tabular numbers everywhere.

## Signature elements

- **Trend ladder** (`TrendLadder.tsx`): price and the 20/50/200-day averages on one scale. Averages sit on the
  rail, price above it, colored by trend. Labels that crowd drop to a second row. A text summary is exposed to
  screen readers.
- **Leverage meter** (`LeverageMeter.tsx`): orange fill from 1.0x to the tier max, with a notch for the target.

## Layout and interaction

- Mobile first. One column on phones; from `lg` the market panel is sticky on the left and vaults are on the right.
- Manage opens a native `<dialog>`: a bottom sheet on phones, a right drawer from `lg`. Focus trap and Esc come
  from the platform. Toasts are a `popover` so they render above open dialogs.
- Every write shows its step ("Approve vBTC (1 of 2): confirm in wallet…"). Blocked actions explain why and what
  to do next instead of failing on-chain.
- Touch targets ≥ 44px, visible focus rings, `prefers-reduced-motion` respected, no emoji icons (Lucide).
