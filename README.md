<p align="center">
  <img src="public/favicon.svg" alt="Pyre logo" width="96" height="96">
</p>

<h1 align="center">Pyre</h1>

<p align="center">
  <strong>Wallet cleaner for <a href="https://robinhoodchain.blockscout.com">Robinhood Chain</a> (chain id 4663).</strong>
</p>

Pyre burns spam tokens and bait NFTs, revokes leftover token approvals, and sweeps quoted junk to ETH. Stock Tokens and stables stay locked.

Pyre is non-custodial. It never sees a private key, and every burn, revoke, and swap is a transaction you sign in your own wallet.

**Try it on mainnet:** the Pyre cleaner is live on **Robinhood Chain mainnet** at **[pyre-mu.vercel.app](https://pyre-mu.vercel.app)**. Connect a Robinhood Chain wallet to scan and clean it with real assets.

> **Reactive Omni Buildathon.** This branch (`reactive-omni-buildathon`) adds **Pyre Reactive**, an autonomous mode where spam burns itself and unlimited approvals revoke themselves, with no bot and no signature. Live demo: **[daveboycyber.github.io/pyre](https://daveboycyber.github.io/pyre/)**. Jump to [Pyre Reactive](#pyre-reactive-reactive-omni-buildathon).

---

## Pyre Reactive (Reactive Omni Buildathon)

**Track:** Set It and Forget It · **Event:** [Reactive Omni Buildathon](https://dorahacks.io/hackathon/reactive-omni-buildathon) · **Demo:** [daveboycyber.github.io/pyre](https://daveboycyber.github.io/pyre/)

The main app cleans a wallet when you ask, and you sign every line. Pyre Reactive does it on its own. A wallet opts in once and delegates itself to a small guard contract (EIP-7702). From then on, a Reactive contract on Lasna watches the wallet on Base Sepolia. When a token arrives or the wallet grants an unlimited approval, it calls back and the wallet burns the token or revokes the approval itself. No keeper or server is involved, and the user doesn't need to be online.

| Step | Chain | What happens |
|------|-------|--------------|
| **1. Something lands** | Base Sepolia | A token is sent to the wallet, or the wallet emits `Approval(wallet, spender, value)`. |
| **2. Lasna reacts** | Reactive Lasna | `PyreReactive` is subscribed only to `Transfer(*, wallet)` and `Approval(wallet, *)` for each protected wallet. `react()` drops zero-value and ERC-721 logs and requests a callback. |
| **3. Policy decides** | Base Sepolia | `PyreCleaner.onCleanRequest` accepts calls only from the callback proxy on behalf of `PyreReactive`. It then checks the wallet's opt-in, its 7702 delegation, and the trusted, spam and blocked lists. |
| **4. Guard cleans** | The wallet | `PyreGuard`, running as the wallet's code, does `approve(spender, 0)` or sends the token to `0x…dEaD`. It can do nothing else, and only `PyreCleaner` can call it. |

### Deployed contracts

| Contract | Chain | Address |
|---|---|---|
| [`PyreReactive`](contracts/PyreReactive.sol) | Lasna (5318007) | [`0x41aFefbF800c177Ae7e5a4fB0bf54143DBcf56B5`](https://lasna.reactscan.net/address/0x41aFefbF800c177Ae7e5a4fB0bf54143DBcf56B5) |
| [`PyreCleaner`](contracts/PyreCleaner.sol) | Base Sepolia (84532) | [`0x268B8DD4c541419010Bd45A36Fb576738f086Aee`](https://sepolia.basescan.org/address/0x268B8DD4c541419010Bd45A36Fb576738f086Aee) |
| [`PyreGuard`](contracts/PyreGuard.sol) | Base Sepolia (84532) | [`0x9F220C9d986f031a0c8E64cfc8D83C288d794e50`](https://sepolia.basescan.org/address/0x9F220C9d986f031a0c8E64cfc8D83C288d794e50) |

Built with Solidity 0.8.29 (Foundry profile `reactive`) and `reactive-lib-omni` v0.1.0 (vendored in `contracts/lib/`). The deployed bytecode of all three matches this source.

### On-chain proof

| Loop | Origin (Base Sepolia) | Reactive (Lasna) | Callback (Base Sepolia) |
|---|---|---|---|
| Before delegation | [`0x3be2fd71…`](https://sepolia.basescan.org/tx/0x3be2fd7177b35ca3288a17e34336595aea000df216a53647fd15b906428a15f5) | [`0xb1f4a4d4…`](https://lasna.reactscan.net/tx/0xb1f4a4d4beff5cefbe962328242a538a8176e0cfc7388953e02869e4ade96acb) | [`0x554138b4…`](https://sepolia.basescan.org/tx/0x554138b4ed42b3ca826d3473baf2a385134bccdc7524b7e546431331b3ef1707): `CleanSkipped(NotDelegated)`, correctly left alone |
| After delegation | 1 test token sent to the wallet | [`0x75d64413…`](https://lasna.reactscan.net/tx/0x75d644137dd0e74665e9f125fc04da25aae9889c5c96c2252b45d24aaf1a2811) | [`0x3b5decf0…`](https://sepolia.basescan.org/tx/0x3b5decf0ababb702797f36edb5e5b3438dd198726253a65d3ddad6029dbc6f61): token sent to `0x…dEaD`, `CleanExecuted(success: true)` |

### Try it

- **Demo page:** [daveboycyber.github.io/pyre](https://daveboycyber.github.io/pyre/), served by GitHub Pages from [`docs/index.html`](docs/index.html). Connect a wallet and the page switches it to Base Sepolia, adding the network if the wallet doesn't have it. It then shows your policy and delegation status, lets you opt in or out, and lists recent cleans for your wallet.
- **Delegate with Foundry.** Browser wallets can't sign a 7702 delegation to an arbitrary contract yet. This command delegates and opts in with one transaction:
  ```bash
  cast send 0x268B8DD4c541419010Bd45A36Fb576738f086Aee "setPolicy(bool,bool,bool)" true true true \
    --auth 0x9F220C9d986f031a0c8E64cfc8D83C288d794e50 --private-key $WALLET_KEY --rpc-url https://sepolia.base.org
  ```
- **Watch list.** The `PyreReactive` owner adds each wallet with `watch(wallet)` on Lasna. Subscriptions are per wallet on purpose, because a wildcard subscription paid for every ERC-20 event on the chain and fell into debt. So far only the operator wallet is watched.
- **In-app route:** `npm run dev`, then open `http://localhost:8080/reactive`.

Deploy steps, the full policy table, and the demo script are in [`contracts/README.md`](contracts/README.md#reactive-omni-buildathon-branch-reactive-omni-buildathon).

### Limits

- Pyre Reactive is testnet only (Base Sepolia → Lasna), because Robinhood Chain is not a Reactive origin chain yet. The regular Pyre cleaner, where you sign each action, is live on Robinhood Chain mainnet at [pyre-mu.vercel.app](https://pyre-mu.vercel.app).
- The demo policy (`burnUntrusted`) burns every incoming token that isn't marked trusted. A real wallet should rely on spam lists and trusted tokens.
- Anyone can send tokens to a watched wallet, and each event costs a reactive execution and a callback, so both contracts have to stay funded and out of debt.
- A compromised cleaner owner or reactive contract could burn or revoke for opted-in wallets. It could not move funds anywhere except `0x…dEaD`.

---

## How it works

| Step | What happens |
|------|--------------|
| **1. Connect** | Robinhood Wallet, MetaMask, Rabby, Ledger, or any WalletConnect wallet. |
| **2. Scan** | Pyre reads ERC-20s, NFTs, and open allowances for the address from Blockscout. |
| **3. Review** | Each asset is classified with evidence attached. Spam is pre-selected. Stock Tokens, majors, and stables cannot be selected. |
| **4. Sign** | Every action is simulated before you sign it, and its receipt is checked afterwards. You approve each line. |

### What it does

- **Burn spam.** Uses a real `burn` when the token supports it. Otherwise it sends the tokens to `0x…dEaD`.
- **Revoke approvals.** Resets unlimited allowances on Permit2 and known spenders to zero.
- **Sweep to ETH.** Sells spam only when there is a real ETH route and the quote clears gas plus fees.
- **Dismiss.** Hides assets you want to keep out of the review list. You can restore them later.

### Safety rules

- **Stock Tokens are never burned.** The registry comes from a same-origin snapshot of the official Stock Token list (194 addresses on chain 4663). If the registry can't load, Pyre fails closed and selects nothing.
- Dust Stock Tokens are only swapped when the quote clears gas plus the batch fee.
- If the on-chain fee is higher than the fee shown on the review screen, Pyre refuses to send. Rescan to see the new fee.
- If a batch fee is paid but the burns fail, the fee is recorded as a credit for the next clean.

---

## Fees

| Action | Cost |
|--------|------|
| Single burn or revoke | Free (network gas only) |
| Batch clean (2+ actions) | Flat **0.0005 ETH** per batch, paid via `PyreBatch.collectFee()` |
| Sweep (quoted spam → ETH) | **1.25%** of the ETH received |

All fees go to the public treasury [`0xD456De00…F5BB88d6`](https://robinhoodchain.blockscout.com/address/0xD456De00CB1b20F90D7F7F2A5A38F211f5BB88d6). The live fee is always read from the contract, never from the frontend.

## Contract

| | |
|---|---|
| **PyreBatch (live)** | [`0xcB157e4D7035F9a38b9e0B92b89E544e378c1490`](https://robinhoodchain.blockscout.com/address/0xcB157e4D7035F9a38b9e0B92b89E544e378c1490) |
| Source | [`contracts/PyreBatch.sol`](contracts/PyreBatch.sol) (solc 0.8.37, optimizer off) |
| Fee cap | `MAX_PROTOCOL_FEE = 0.01 ether`, hard-coded |
| Ownership | Two-step (`transferOwnership` → `acceptOwnership`) |

EOA wallets only call `collectFee()`. `clean()` is self-only (`msg.sender == address(this)`) and is reserved for a future smart-account / EIP-7702 flow, so a shared deployment can never be used to spend other people's approvals. Deploy and owner operations are documented in [`contracts/README.md`](contracts/README.md).

---

## Project layout

```
contracts/                PyreBatch.sol, Reactive contracts (PyreReactive, PyreCleaner, PyreGuard),
                          Foundry tests and deploy scripts
docs/index.html           Pyre Reactive demo page (GitHub Pages)
src/routes/               /, /clean, /fees, /reactive, /privacy, /terms
src/components/
  layout/                 Header, footer, logo
  landing/                Hero preview, feature grid, FAQ, CTA banner
  cleaner/                Cleaner page, stepper, asset and fee rows
  legal/                  Privacy and terms pages
  ui/ brand/ wallet/      Shared primitives, token marks, wallet dialog
src/lib/
  web3/                   Scan, classify, execute, receipts, fees, sweep, credits,
                          reactive.ts (Reactive demo addresses + ABI)
  brand/                  Stock Token logo data
  site-nav.ts storage.ts  Shared nav config and safe localStorage helpers
public/                   Static assets incl. the Stock Token snapshot
scripts/                  Build, migration, preview and smoke-test tooling
```

## Security

Pyre handles user funds, so please **do not open public issues for vulnerabilities**. Report them privately. See [SECURITY.md](SECURITY.md) for how and what is in scope.

## Disclaimer

Pyre is provided as-is with no warranty. Burns and approval revokes are irreversible. Review every transaction before you sign it.
