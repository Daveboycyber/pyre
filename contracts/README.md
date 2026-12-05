# PyreBatch

The on-chain fee gate for [Pyre](../README.md) on **Robinhood Chain (chain id 4663)**.

PyreBatch does one job today: it collects Pyre's flat batch fee in ETH and forwards it to the treasury in the same transaction. It never holds user funds, never holds token approvals, and never touches a user's tokens. Every burn and revoke is a separate transaction the user signs from their own wallet.

---

## Deployments

| | Address | Status |
|---|---|---|
| **PyreBatch (hardened)** | [`0xcB157e4D7035F9a38b9e0B92b89E544e378c1490`](https://robinhoodchain.blockscout.com/address/0xcB157e4D7035F9a38b9e0B92b89E544e378c1490) | **Live**. Used by the app |
| PyreBatch (original) | [`0x92C5eAaBdaDFF7575c3f19B6ce3f86e8F9b5126B`](https://robinhoodchain.blockscout.com/address/0x92C5eAaBdaDFF7575c3f19B6ce3f86e8F9b5126B) | Retired. Do not use |

### Live configuration

Read from the chain on 2026-10-15:

| Setting | Value |
|---|---|
| `protocolFee` | `500000000000000` wei (**0.0005 ETH**) |
| `MAX_PROTOCOL_FEE` | `10000000000000000` wei (**0.01 ETH**), hard-coded |
| `treasury` | [`0xD456De00CB1b20F90D7F7F2A5A38F211f5BB88d6`](https://robinhoodchain.blockscout.com/address/0xD456De00CB1b20F90D7F7F2A5A38F211f5BB88d6) |
| `owner` | `0x88A0fE4b665fAdA92268F8a7b941837836dAa944` |
| `pendingOwner` | none |

### Build settings

The deployed runtime bytecode matches [`PyreBatch.sol`](PyreBatch.sol) **byte for byte** (excluding the metadata hash) when compiled with:

| | |
|---|---|
| Compiler | `solc 0.8.37` |
| Optimizer | **off** |
| EVM version | compiler default |

See [Verify the deployment](#verify-the-deployment) to reproduce this check.

---

## How the app uses it

```
User clicks "Sign 7 actions"
  │
  ├─ 1. app reads protocolFee() on-chain
  │      └─ if it is higher than the fee shown on screen, the app stops (never overcharges)
  │
  ├─ 2. wallet signs collectFee() with value = protocolFee
  │      └─ PyreBatch forwards the fee to the treasury and refunds any excess
  │      └─ if this reverts, no burns start and nothing is charged
  │
  └─ 3. wallet signs each burn / revoke directly against the token contract
```

- Single actions are free. The fee only applies to batches of 2+ actions.
- The fee is read from the contract at sign time. The `VITE_PYRE_FEE_WEI` env value is only what the UI shows before that read.
- The frontend address lives in [`src/lib/web3/fees.ts`](../src/lib/web3/fees.ts) (`LIVE_PYRE_BATCH`) and can be overridden with `VITE_PYRE_BATCH`.

---

## Interface

### User functions

| Function | Who | What it does |
|---|---|---|
| `collectFee()` payable | anyone | Requires `msg.value >= protocolFee`. Sends `protocolFee` to `treasury`, refunds the rest to the caller, emits `FeePaid`. |
| `receive()` | anyone | Plain ETH transfers behave exactly like `collectFee()`. |
| `clean(Call[] calls)` payable | **only the contract itself** | Takes the fee, then runs each call and emits `CallFailed` for any that revert. Reserved for a future smart-account / EIP-7702 flow. See [Security model](#security-model). |

### Owner functions

| Function | Notes |
|---|---|
| `setProtocolFee(uint256)` | Reverts with `FeeTooHigh` above `MAX_PROTOCOL_FEE`. |
| `setTreasury(address payable)` | Reverts with `ZeroAddress` for `address(0)`. |
| `transferOwnership(address)` | Step 1 of 2. Sets `pendingOwner`. |
| `acceptOwnership()` | Step 2 of 2. Must be called by `pendingOwner`. |
| `renounceOwnershipTransfer()` | Cancels a pending transfer. |

### Events

| Event | When |
|---|---|
| `FeePaid(address indexed payer, uint256 amount)` | Every successful fee payment |
| `CallFailed(uint256 index, bytes reason)` | A call inside `clean()` reverted |
| `ProtocolFeeUpdated(uint256 fee)` | Fee changed |
| `TreasuryUpdated(address treasury)` | Treasury changed |
| `OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner)` | Transfer started. Also emitted with `newOwner = 0` on cancel |
| `OwnershipTransferred(address indexed previousOwner, address indexed newOwner)` | Deploy, and on `acceptOwnership` |

### Errors

`InsufficientFee` · `NotOwner` · `NotPendingOwner` · `NotSelf` · `FeeTransferFailed` · `ZeroAddress` · `FeeTooHigh`

---

## Security model

**What holds:**

- **No custody.** The contract keeps no balance. Each payment is forwarded and any excess refunded in the same call.
- **No approval risk.** `clean()` only runs when `msg.sender == address(this)`, so a shared deployment can never be used to move other people's tokens through approvals they granted.
- **Bounded fee.** The owner cannot set the fee above 0.01 ETH, and the app never sends more than the fee the user was shown.
- **Fee changes cannot overcharge.** If the owner raises the fee while a user's transaction is pending, that transaction reverts with `InsufficientFee` because the app sends the exact amount. If the owner lowers it, the difference is refunded.
- **Reentrancy.** A caller re-entering through the refund must pay again. Nothing can be withdrawn.
- **Two-step ownership** prevents handing the contract to a mistyped address.

**Known limitations** (none affect the current `collectFee()` flow):

| # | Area | Detail |
|---|---|---|
| 1 | EIP-7702 path (not used yet) | Under 7702 delegation the code runs on the user's own storage, where `protocolFee`, `treasury` and `owner` are all zero. No fee would be collected, and `receive()` would bounce every incoming ETH transfer back to its sender. **Do not delegate a wallet to this contract.** The 7702 flow needs its own implementation with constants and a plain `receive()`. |
| 2 | Treasury setting | `setTreasury` accepts the contract's own address. Doing so makes every fee payment recurse and revert, which blocks all batch cleans until it is changed back. Treat it as an owner mistake to avoid. |
| 3 | Key management | `owner` and `treasury` are currently single-key wallets (EOAs). A multisig for both is recommended before significant volume. |
| 4 | Treasury liveness | If the treasury is a contract that rejects ETH, every fee payment reverts and batch cleans stop. Single, free actions still work. |

To report a vulnerability, see [SECURITY.md](../SECURITY.md). Please do not open a public issue.

---

## Verify the deployment

Anyone can confirm that the live contract is this source:

```bash
RPC=https://rpc.mainnet.chain.robinhood.com
ADDR=0xcB157e4D7035F9a38b9e0B92b89E544e378c1490

# Bytecode on chain
cast code $ADDR --rpc-url $RPC > onchain.hex

# Bytecode from source (same settings as the deploy)
forge inspect contracts/PyreBatch.sol:PyreBatch deployedBytecode --use 0.8.37 > local.hex

# Compare everything before the CBOR metadata (starts at "a264697066")
python3 - <<'PY'
strip = lambda h: h.strip()[2:].split("a264697066")[0]
print("MATCH" if strip(open("onchain.hex").read()) == strip(open("local.hex").read()) else "DIFFERENT")
PY

# Live settings
cast call $ADDR "protocolFee()(uint256)" --rpc-url $RPC
cast call $ADDR "treasury()(address)"    --rpc-url $RPC
cast call $ADDR "owner()(address)"       --rpc-url $RPC
```

---

## Deploy

Requires [Foundry](https://book.getfoundry.sh). Build with the same settings as above (solc 0.8.37, optimizer off) so the bytecode stays reproducible.

```bash
export RH_RPC_URL="https://rpc.mainnet.chain.robinhood.com"
export PRIVATE_KEY=0x...      # deployer, becomes owner. Never commit this
export TREASURY=0x...         # must not be address(0) or the contract itself
export FEE_WEI=500000000000000  # 0.0005 ETH, must be <= 0.01 ETH

forge create contracts/PyreBatch.sol:PyreBatch \
  --use 0.8.37 \
  --rpc-url "$RH_RPC_URL" \
  --private-key "$PRIVATE_KEY" \
  --broadcast \
  --constructor-args "$TREASURY" "$FEE_WEI"
```

**After deploying:**

1. Verify the source on [Blockscout](https://robinhoodchain.blockscout.com).
2. Run the [verification steps](#verify-the-deployment) against the new address.
3. Update `LIVE_PYRE_BATCH` in `src/lib/web3/fees.ts`, or set `VITE_PYRE_BATCH` on Vercel.
4. Move ownership to a multisig with `transferOwnership` → `acceptOwnership`.
5. Update the [Deployments](#deployments) table in this file.

## Owner operations

```bash
# Change the fee (wei, max 0.01 ETH)
cast send $ADDR "setProtocolFee(uint256)" 400000000000000 --rpc-url $RPC --private-key $OWNER_KEY

# Change the treasury
cast send $ADDR "setTreasury(address)" 0xNEW_TREASURY --rpc-url $RPC --private-key $OWNER_KEY

# Hand over ownership (two steps)
cast send $ADDR "transferOwnership(address)" 0xNEW_OWNER --rpc-url $RPC --private-key $OWNER_KEY
cast send $ADDR "acceptOwnership()"                      --rpc-url $RPC --private-key $NEW_OWNER_KEY
```

A fee change takes effect immediately. Users with a transaction already in flight are protected: a higher fee reverts their transaction instead of charging more.

---

## Reactive Omni Buildathon (branch `reactive-omni-buildathon`)

Autonomous cleaning: when a protected wallet receives a spam token or grants a risky approval on Base Sepolia, Reactive Network notices and Pyre burns the token or revokes the approval, without the user signing anything.

| Contract | Role | Chain | Address |
|---|---|---|---|
| [`PyreReactive.sol`](PyreReactive.sol) | Watches protected wallets' ERC-20 Transfer (incoming) and Approval events and requests a callback | Lasna (5318007) | [`0x41aFefbF800c177Ae7e5a4fB0bf54143DBcf56B5`](https://lasna.reactscan.net/address/0x41aFefbF800c177Ae7e5a4fB0bf54143DBcf56B5) |
| [`PyreCleaner.sol`](PyreCleaner.sol) | Receives authenticated callbacks, applies the wallet's policy, tells its guard what to do | Base Sepolia (84532) | [`0x268B8DD4c541419010Bd45A36Fb576738f086Aee`](https://sepolia.basescan.org/address/0x268B8DD4c541419010Bd45A36Fb576738f086Aee) |
| [`PyreGuard.sol`](PyreGuard.sol) | EIP-7702 delegate. Only the cleaner can call it, and only to set an allowance to 0 or send a token to `0x…dEaD` | Base Sepolia | `0x9F220C9d986f031a0c8E64cfc8D83C288d794e50` |

```
Base Sepolia                      Lasna                         Base Sepolia
spam Transfer / Approval  ──►  PyreReactive.react()  ──►  callback proxy ──► PyreCleaner.onCleanRequest
 (to/owner = wallet)            narrowed subscriptions          │                 │ policy + 7702 check
                                                                │                 ▼
                                                                └────────►  wallet (PyreGuard) ── burn / revoke
```

### Live proof (origin → reactive → callback)

| Step | Chain | Transaction |
|---|---|---|
| Origin Transfer | Base Sepolia | [`0x3be2fd7177b35ca3288a17e34336595aea000df216a53647fd15b906428a15f5`](https://sepolia.basescan.org/tx/0x3be2fd7177b35ca3288a17e34336595aea000df216a53647fd15b906428a15f5) |
| Reactive execution | Lasna | [`0xb1f4a4d4beff5cefbe962328242a538a8176e0cfc7388953e02869e4ade96acb`](https://lasna.reactscan.net/tx/0xb1f4a4d4beff5cefbe962328242a538a8176e0cfc7388953e02869e4ade96acb) |
| Callback delivered | Base Sepolia | [`0x554138b4ed42b3ca826d3473baf2a385134bccdc7524b7e546431331b3ef1707`](https://sepolia.basescan.org/tx/0x554138b4ed42b3ca826d3473baf2a385134bccdc7524b7e546431331b3ef1707) |

That callback emitted `CleanSkipped(reason: NotDelegated)`: the wallet had opted in but was not delegated to PyreGuard yet, so the cleaner left it alone, as designed. After the wallet was delegated, the next incoming transfer was burned with no signature:

| Step | Chain | Transaction |
|---|---|---|
| Reactive execution (`CleanRequested`) | Lasna | [`0x75d644137dd0e74665e9f125fc04da25aae9889c5c96c2252b45d24aaf1a2811`](https://lasna.reactscan.net/tx/0x75d644137dd0e74665e9f125fc04da25aae9889c5c96c2252b45d24aaf1a2811) |
| Callback: 1 token sent to `0x…dEaD`, `CleanExecuted(success: true)` | Base Sepolia | [`0x3b5decf0ababb702797f36edb5e5b3438dd198726253a65d3ddad6029dbc6f61`](https://sepolia.basescan.org/tx/0x3b5decf0ababb702797f36edb5e5b3438dd198726253a65d3ddad6029dbc6f61) |

Checked on 2026-12-05: the deployed runtime bytecode of all three contracts matches this source (`FOUNDRY_PROFILE=reactive`, immutables and metadata masked), `_CALLBACK_SENDER` is the PyreReactive address, `guard()` is PyreGuard, `PyreGuard.CLEANER()` is PyreCleaner, and both contracts have zero debt. Only the operator wallet `0x35d8D13dAF9be2Bdb2d090169620d03a1298f444` is watched so far.

### What gets cleaned

A wallet opts in with `PyreCleaner.setPolicy(enabled, burnUntrusted, revokeUnlimited)`, called from the wallet itself, and must be delegated to the cleaner's `guard()`.

| Event | Cleaned when | Never when |
|---|---|---|
| Incoming `Transfer` | token is on Pyre's global spam list or the wallet's own spam list, or `burnUntrusted` is on | the wallet trusts the token (`setTrustedTokens`) |
| `Approval` | spender is on a global or wallet block list, or `revokeUnlimited` is on and the approval is unlimited | the wallet trusts the spender (`setTrustedSpenders`) |

Zero-value events are ignored: zero transfers (address poisoning) leave nothing to burn, and zero approvals are revocations, including the cleaner's own, so there's no feedback loop. ERC-721 events (same signatures, no data) are ignored too. A token that reverts or burns gas makes the callback emit `CleanExecuted(..., success: false)` instead of reverting.

### Why the subscriptions are per wallet

The first version subscribed to `Transfer`/`Approval` from **any** contract with all topics wildcarded. That fires `react()` plus a paid callback for every ERC-20 event on Base Sepolia, so debt grew faster than deposits could clear it and subscriptions stayed inactive. `PyreReactive` now subscribes only to `Transfer(*, wallet)` and `Approval(wallet, *)` for each protected wallet. Add or remove wallets with `watch` / `unwatch` (owner only).

### Deploy

Both contracts must trust each other's address, so predict the reactive address first. Use one deployer key on both chains, and send nothing else from it on Lasna between the two steps.

```bash
cd contracts
export PRIVATE_KEY=0x...                        # deployer, never commit
export LASNA_RPC=https://lasna-rpc.rnk.dev/
export BASE_SEPOLIA_RPC=https://sepolia.base.org
export DEPLOYER=$(cast wallet address --private-key $PRIVATE_KEY)
export AUTHORIZED_REACTIVE=$(cast compute-address $DEPLOYER --nonce $(cast nonce $DEPLOYER --rpc-url $LASNA_RPC) | awk '{print $NF}')

# 1. Base Sepolia: PyreCleaner (funded 0.01 ETH for callbacks) + PyreGuard
FOUNDRY_PROFILE=reactive forge script script/DeployPyreCleaner.s.sol --rpc-url $BASE_SEPOLIA_RPC --broadcast
export CLEANER=0x...                            # from the output
export GUARD=0x...

# 2. Lasna: PyreReactive (funded 1 REACT), refuses to deploy if the address doesn't match
export WALLETS=0xWallet1,0xWallet2
FOUNDRY_PROFILE=reactive forge script script/DeployPyreReactive.s.sol --rpc-url $LASNA_RPC --broadcast
export REACTIVE=$AUTHORIZED_REACTIVE

# Sanity checks
cast call $CLEANER "_CALLBACK_SENDER()(address)" --rpc-url $BASE_SEPOLIA_RPC   # == $REACTIVE
cast call 0x8888888888888888888888888888888888888888 "debt(address)(uint256)" $REACTIVE --rpc-url $LASNA_RPC   # 0
```

If the reactive contract ever has debt, pay it from its balance with `cast send $REACTIVE "coverDebt()" --value <wei> --rpc-url $LASNA_RPC --private-key $PRIVATE_KEY`.

### Demo: origin → reactive → callback

```bash
export WALLET_KEY=0x...                          # a protected test wallet (one of $WALLETS)
export WALLET=$(cast wallet address --private-key $WALLET_KEY)

# Delegate the wallet to PyreGuard (EIP-7702) and opt in, in one transaction
cast send $CLEANER "setPolicy(bool,bool,bool)" true true true \
  --auth $GUARD --private-key $WALLET_KEY --rpc-url $BASE_SEPOLIA_RPC
cast call $CLEANER "isDelegated(address)(bool)" $WALLET --rpc-url $BASE_SEPOLIA_RPC   # true

# Origin tx: an unlimited approval to some spender
cast send $TOKEN "approve(address,uint256)" 0x000000000000000000000000000000000000bad1 \
  $(cast max-uint) --private-key $WALLET_KEY --rpc-url $BASE_SEPOLIA_RPC
```

Then find the reactive transaction on [Lasna Reactscan](https://lasna.reactscan.net) (the `CleanRequested` event on `$REACTIVE`) and the callback on Base Sepolia (the `CleanExecuted` event on `$CLEANER`). After that, `allowance(wallet, 0x…bad1)` is 0. To show a burn, send any token the wallet doesn't trust to `$WALLET`.

### Limitations

- **Trust model.** A compromised cleaner owner or reactive contract can burn tokens or revoke approvals of opted-in wallets. It can't move funds anywhere else. Use `setTrustedTokens` / `setTrustedSpenders` for anything that matters.
- **`burnUntrusted` is aggressive.** It burns every incoming token that isn't trusted, so it's meant for burner/demo wallets. Real wallets should rely on the spam lists.
- **Spam costs gas.** Anyone can send tokens to a watched wallet, and each one costs a reactive execution and a callback. Keep both contracts funded and watch their balances.
- **One guard per cleaner.** Changing `guard` means wallets have to delegate again.
- **Opting in is not enough on its own.** A wallet also has to be watched (`watch`, owner only) on Lasna, so wallets that only call `setPolicy` from the demo page are not cleaned.
- **Public RPC limits.** `sepolia.base.org` caps `eth_getLogs` at 200 blocks, and the Lasna RPC at 30,000. The demo page reads events through `base-sepolia-rpc.publicnode.com`.
- Base Sepolia only for now. Robinhood Chain isn't a Reactive origin chain yet.
