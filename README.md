# Reactive Stop-Loss Guard

**An unattended, seconds-level stop-loss for on-chain positions — a Reactive Smart Contract watches the price so you don't have to.**

Built for the **Reactive Omni Buildathon** (DoraHacks), **Track 1 — Every Second Counts**.
Live proof on testnet: Base Sepolia (origin/destination) + Lasna (Reactive Network).

Demo video: https://youtu.be/IkSWt9DeY6o

## The problem

On fast chains, a position can go underwater in a single block. A stop-loss only
helps if something is awake to pull the trigger — a keeper bot you run yourself
can crash, lose its keys, or miss the window; a manual exit assumes you're
watching the chart at 3 a.m. What you actually want is a rule that lives on-chain:
*when the price crosses my line, exit — automatically, in seconds, with no
server and no one online.*

## How it works

A user opens a position in `StopLossVault` with a stop price. From that moment,
the exit is fully autonomous:

```
1. ORIGIN      MockPriceOracle on Base Sepolia emits PriceUpdated(token, price, ts)
                    │
2. REACT       ReactiveStopLoss (RSC) on Lasna is subscribed to that event.
               react() compares price vs. the stop. Above the stop → NoBreach,
               nothing happens. At/below the stop → breach.
                    │
3. REQUEST     On breach, the RSC calls the system contract's
               requestCallbackV_1_0(chainId, vault, gasLimit, payload).
               The network picks up the emitted CallbackRequest.
                    │
4. DELIVERY    Reactive Signer delivers the callback on Base Sepolia through
               the callback proxy: deliverCallback → StopLossVault.executeStopLoss(rsc, positionId).
               The vault verifies the caller (the current proxy) and the caller
               identity (the RSC's own address, injected into the payload's first
               slot), re-checks the breach against the live oracle, closes the
               position, and pays the owner amount × price in the pair token.
```

Safety properties, by construction:

- **One-shot latch** — the RSC fires at most once per position; the vault also
  rejects a second execution.
- **Defense in depth** — the vault does not trust the callback blindly: it
  re-reads the oracle and only executes if the price is still at/below the stop.
- **No servers, no keepers** — the trigger, the decision, and the exit are all
  on-chain. The whole trigger → delivery sequence completed in about a minute
  in the live run below.

## Deployed contracts

### Base Sepolia (chain ID 84532) — origin & destination

| Contract | Address |
|---|---|
| MockToken `mTKX` (volatile asset) | `0x4d662EE9138ee4F712be4827541134750C143eEf` |
| MockToken `mUSD` (pair / payout asset) | `0x76269Ac0B62A460743a4F9faCe5330687A488D0A` |
| MockPriceOracle | `0xC2e0a510F3622219dbaebB4d86fff75Bb2b38023` |
| StopLossVault | `0xA1c1E302C4A9A8cedd60B8944dbCA0F72cBEE94F` |
| Callback proxy (current, V_1_0 path) | `0x476F44b11F5C942c58f4c8E3d0300E5710743585` |

### Lasna — Reactive testnet (chain ID 5318007)

| Contract | Address |
|---|---|
| ReactiveStopLoss (RSC, live version) | `0x8cf9e94640244becc02f563c4697265851396a2e` |
| System contract (official) | `0x8888888888888888888888888888888888888888` |

## Live proof — the full loop, on-chain (round 3, 1 Dec 2026)

Scenario: position 3 = 100 mTKX, stop price 1.0 mUSD. Price starts at 1.2,
dips to 1.1 (above the stop — must *not* fire), then crashes to 0.8 (breach).

| Step | Transaction |
|---|---|
| Oracle reset to 1.2 (stage set) | [Base Sepolia ↗](https://sepolia.basescan.org/tx/0x2dbd43d8b1ba7f9cac1aa95b19d45b013e157c9c861b0166ee97331b1b254016) |
| Position 3 opened (100 mTKX, stop 1.0) | [Base Sepolia ↗](https://sepolia.basescan.org/tx/0x953f6eaa8c4a3bc04a66d050f9522a88a8e30a7ba13775eb1a5a5895a5b03201) |
| Smoke: price → 1.1 (origin event) | [Base Sepolia ↗](https://sepolia.basescan.org/tx/0xb01907987ffffe7b02ce996f2d66ed74c76ef12553e4b6095f607506419721dc) |
| Smoke: RSC reacts `NoBreach`, no callback requested | [Lasna ↗](https://lasna.reactscan.net/tx/0x0f4ad8baa1003aee0063d61e27ac3e5fbc4b8564820a83d5485106c6b44a009b) |
| Trigger: price → 0.8 (origin event) | [Base Sepolia ↗](https://sepolia.basescan.org/tx/0x8ff0d012177f5f9fee7b0e6fd666d17346829710c04ba91fdf967196d99ec421) |
| RSC reacts: breach → system contract emits `CallbackRequest` in the same tx | [Lasna ↗](https://lasna.reactscan.net/tx/0x4d0b3e449534dda86de31d422ffaa5a26211ac0a37968780ee35195994424af3) |
| **Delivery: proxy `deliverCallback` → vault executes — `StopLossExecuted`, position closed, 80 mUSD paid out** (100 mTKX × 0.8) | [Base Sepolia ↗](https://sepolia.basescan.org/tx/0x1d56a418aa81a876c34e24e91f6d13bff00daa63efe4e70d2260ba8c3c1f2ff5) |

Setup transactions for the live RSC: deploy on Lasna
([↗](https://lasna.reactscan.net/tx/0xf9e24720ee789419ce497a5a7d9ce3cb1e40fe3133ea3e451a150958ff273321)),
vault authorization `setCallbackConfig(currentProxy, RSC)`
([↗](https://sepolia.basescan.org/tx/0x803622dd8341147ca03a40747aaf985b79143484b69a38fa7df6a9a68dac60a0)),
vault funding at the current proxy via `depositTo`
([↗](https://sepolia.basescan.org/tx/0xd14a426dc2f27d2c7de76c92cae0a3f34cdab9ea702c1391b97f149889464865)).

## Run the tests

```bash
forge test
```

**11 tests, all passing** (6 RSC + 5 vault). Coverage includes: the exact
`requestCallbackV_1_0` configuration emitted on breach (chain, recipient, gas,
payload), zero callback requests above the stop, the one-shot latch, RSC debt
behavior, and the vault's caller/identity checks, breach re-check, one-shot
execution, and exact payout math (100 mTKX @ 0.8 → 80 mUSD).

Layout: `src/` (vault, oracle, tokens, RSC + minimal self-authored Reactive
interfaces), `script/` (deploy / open-position / set-price), `test/`.

## Integration notes (for other builders)

These are the configuration details that decide whether a Reactive integration
actually delivers. Each one below cost us a live testnet cycle to pin down;
they are stated against the current documentation (dev.reactive.network,
checked Nov–Dec 2026).

1. **Request callbacks through `requestCallbackV_1_0`, not the `Callback`
   event.** Emitting the legacy `Callback` event is documented as deprecated.
   In our first live cycle the RSC emitted only the event: the system contract
   produced no `CallbackRequest`, and the network never picked the callback
   up. With `requestCallbackV_1_0`, the `CallbackRequest` is emitted by the
   system contract inside the reactive transaction itself, and delivery
   followed in about a minute.
2. **Authorize the reactive contract's own address on the destination
   contract.** At delivery, the network overwrites the payload's first slot
   with the address of the reactive contract that requested the callback —
   not the deployer's address. The older "RVM ID = deployer" model no longer
   matches the network; a destination contract that authorizes the deployer
   will revert the delivered call with an ID mismatch.
3. **Take the callback proxy address from the current
   origins-and-destinations page — not the `/legacy/` page.** The legacy page
   still lists the old proxy for Base Sepolia (`0xa6eA49Ed…`). Deliveries on
   the current path arrive from the current proxy (`0x476F44b1…`). A vault
   that authorizes only the legacy proxy rejects the real delivery with
   "caller not callback proxy" — the delivery is attempted, fails, and is
   still billed (see note 5).
4. **Fund the RSC's reserves with `depositTo` at the system contract before
   its first event.** A plain lREACT balance on the RSC is not the same as
   reserves: react charges drawn against a balance-only contract accrue as
   debt, and a contract in debt "goes quiet" — subsequent events are skipped,
   not queued. We fund 0.3 lREACT as balance and `depositTo` 0.1 lREACT as
   reserves immediately after deployment, before any price event can arrive.
5. **Keep the destination contract funded and debt-free at the delivering
   proxy.** Callbacks are billed to the recipient at the proxy that delivers
   them, drawn from reserves held there. A contract in debt at that proxy
   receives nothing — the proxy reverts with `InDebt` before attempting
   delivery — and a failed callback still costs a fee, which is exactly how
   a debt appears. Before triggering, check `reserves`/`debts` for your
   contract at the *current* proxy and `depositTo` enough to cover the
   delivery with margin (a successful delivery here cost ~1e-6 ETH; the
   failed one ~5.9e-7 ETH).

A corollary worth knowing: when a callback seems "stuck", check the
destination contract's **internal transactions** on the explorer. Callback
records visible through the Lasna-side helpers do not necessarily show a
failed destination-side attempt; in our second cycle the delivery had been
attempted (and had failed) within ~40 seconds while the Lasna-side view
still read as "not recorded yet".

## Honest limits

The trigger is the oracle's price crossing the stop — this is a stop-loss,
not a rug detector. If a pair becomes untradeable (liquidity gone, transfers
blocked) or the oracle goes stale, no exit mechanism can manufacture a fill.
The vault uses mock tokens and a mock oracle on testnet; a production version
would plug in a real price feed and a real DEX route behind the same vault
interface.

## License

MIT
