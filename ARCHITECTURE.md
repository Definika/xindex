# Xindex Architecture

Xindex turns a portfolio of tokens into a single ERC-20 index token. A wallet the factory's owner approved creates an
index and chooses each coin's percentage, anyone can mint it with USDC or USDT, and anyone can burn it back into USDC
or USDT, or in kind. Every index is fully backed, in kind, by the tokens it holds. Its constituents never change, and
its percentages change only when its creator proposes new ones behind 7 days of notice; it rebalances back toward
them through an auction that only the factory's owner or guardian opens and anyone fills, in which the executor names
the units each coin is to have and the index checks a gain in units. No contract reads a price. A price enters in one
place, and there it can only refuse a fill: the quote every start posts, the owner's or guardian's own figures
(section 3.9). No admin can touch user funds; the owner's and the guardian's Safes start each rebalance and post its
quote, and no other protocol key or bot is involved in rebalancing.

**Xindex is three deployments: on Ethereum, on BNB Chain and on Base** (`docs/design/bnb-chain.md` and
`docs/design/base.md`): the same contracts on each, sharing nothing, each holding its own chain's tokens in kind, so
an index lives on one chain and none spans two. The BNB Chain side and the Base side are each an address book, a
list, deploy checks and a fork suite (`script/BnbChainAddresses.sol`, `script/BaseAddresses.sol`) over the same
contracts, and everything below describes all three deployments unless it names Ethereum's list, Wormhole or the
restock service, which are
Ethereum's. Base lists 500 tokens: WETH and AERO, issued there, ZRO, thirteen copies its own bridge mints
of coins on Ethereum's list, the six Coinbase Wrapped coins, and the 478 stock tokens Base's own asset list names, all
Coinbase's, which are precompiles of Base and are tested on Base's node (`docs/design/coinbase-on-base.md`). Pyth
publishes a feed for 265 of the stocks, which the keeper prices them at; the roles' quote prices any of them.

**On Ethereum one index holds up to 200 coins, of the top 300 and of Ondo's stocks and ETFs**
(`docs/design/wormhole-legs.md`). An index holds Ethereum ERC-20s in kind: the issuer's own
contract where Ethereum has one, and otherwise the copy Wormhole's token bridge wraps from the chain that has it.
Nothing crosses a chain inside a protocol contract: the app and the fillers bridge, the keeper's own executor among
them (section 5). There is no vault, no proof and no bridge of ours.

This file describes the contracts **as built**: `WeightedIndexFactory`, the `WeightedHub` it clones, `WeightedMath`,
`IndexZap`, `BasketBuilder` and `MintRequests`. The rebalance is judged on units (`docs/design/rebalance.md`, the
"spec"), which replaced the Pyth-priced settlement of v5; `audits/retired/oracle.md` records what went with it. Only the
owner or guardian starts a rebalance, and every start posts a quote that can only refuse a fill
(section 3.9). Pyth's check of every fill and the creation's check of units against weights at Pyth's prices, built
after the oracle-free rebalance, went with that change (`audits/retired/quoted-rebalance.md`); section 3.10 keeps
their history. An index's creator can change the weights behind a notice (`docs/design/changeable-weights.md`), a
creation can issue the index's first shares in the same call, and the owner or guardian may start a rebalance a
week after any fill. The rest of v5 stands
(`docs/design/custom-weights.md`, the "v5 spec", whose sections on Pyth describe the design that was replaced).
`WeightedHub` keeps the issue, redeem, claims, recipient checks and backing post-check of v4 Stage A
(`docs/design/stage-a-spec.md`); v4's market-cap hub and factory, Stage B's vaults and proofs, and v5's Pyth-priced
settlement are retired (section 11). Internal reviews of v5: `audits/internal/v5-review.md` and
`audits/internal/v5-logic-review.md`. The oracle-free mechanism was red-teamed by reviewers who did not
design it (`audits/internal/red-team-rw.md`, RW-1 to RW-10). Nothing has had an external audit, and nothing is deployed
on a mainnet.

## 1. Goals and constraints

| Requirement (from the product brief) | How the contracts meet it |
|---|---|
| Create a portfolio as one ERC-20, any name/symbol | `WeightedIndexFactory.createAndIssue(name, symbol, components, params, shares, to)` deploys a `WeightedHub` clone with free-form name and symbol and issues its first shares in the same call, the basket pulled from the creator; `createIndex(name, symbol, components, params)` creates one with no shares, for an index too wide for one transaction. Only a wallet the factory's owner approved creates one (`setApprovedCreator`); no contract compares the units it names with its weights, so the app shows every index's coins against them |
| Choose each coin's percentage | Each component carries a weight in basis points, the weights summing to 10,000, set at creation with the coin list; the creator may change the weights later behind a notice of 7 days (`proposeWeights`), never the coins |
| Others can mint the same index | `issue`, `mintWithToken` and `requestMint` are permissionless |
| Decentralized | No custody, no pause of an exit, no upgrade, no key that sets a rebalance's terms (the owner or guardian starts one, and its quote can only refuse a fill); minting alone can be paused, by the owner or guardian; listings take effect after a public 2-day delay with a guardian veto, guardian changes after 7 days |
| Mint and burn | In-kind `issue` / `redeem` on the hub; USDC/USDT through the zap, or at a limit through `MintRequests` |
| Trade the index into other coins | Standard ERC-20 (transferable, listable); the zap burns into USDC or USDT only |
| USDC/USDT in, USDC/USDT out | The zap mints from either stable; the burner chooses the payout token |
| Rebalancing and index price | The units are brought back toward the weights through an auction that the owner or guardian opens, the first after the index's interval (7 to 91 days) and each later one a week after a fill: an executor names the units, and the index accepts them when a weighted gain in units clears a bar that falls with time (section 3) and, at the quote the start posted, the fill brings in at least what it takes out less the quote's tolerance (section 3.9). The quote can only refuse a fill. No contract reads a price; the index price is the basket's value, computed off chain |
| Layer-1 coins | Ethereum tokens, Bitcoin as WBTC, and coins Ethereum lacks as Wormhole-wrapped copies there (SOL and AVAX); XRP, ADA, LTC, DOT, ATOM and BNB are held on BNB Chain |

Constraints kept from v3 and v4: in-kind backing, CREATE2 addresses that commit to their contents, fixed constituents,
reentrancy-guarded untrusted executors, standard ERC-20s only, no admin over funds, and an owner Safe of at least three
signatures. On top of them (`docs/design/fees-builder-requests.md`): fees in shares, a rebalance interval
per index, gated indexes and the streaming fee, as a unit scale, each described below. Creators choose the
percentages, in place of v4's market-cap index, and change them only behind a notice. The settlement is judged on
units, and the roles' quote is a check that can only refuse a fill.

## 2. Components

```
               createIndex(name, symbol, components, params)
   creator ────────────────────────────────► WeightedIndexFactory ──CREATE2 clone──► WeightedHub (ERC-20)
                                              │ listings: a token and its            │ holds the basket
                                              │ decimals (the owner's, at once)      │ issue / redeem in kind
                                              │ guardian, registry                   │ redeemSkipping / claim
                                                                                     │
   owner or guardian ── startRebalance(keepMask, prices, tolerance) ───────────────► │ 2 h notice, 4 h auction
   executor ── executeRebalance(newUnits, data) ───────────────────────────────────► │ gain ≥ bar(t), the quote ─► WeightedMath
            ◄── amountsOut, then the onXindexRebalance callback ──────────────────── │ backing check

   user ── mintWithToken(USDC) ──► IndexZap ── exactOutput swaps ──► Universal Router ──► V3 / V4
        ◄─ burnToToken(USDT)  ───     │      ◄─ exactInput swaps  ──
                                      └──────── issue() / redeem() ───────────────────┘

   requester ── requestMint(USDC, minShares) ──► MintRequests ◄── fill(id) ── minter (holds or issues shares)
             ◄─ shares, at least minShares ─────  (escrow)    ── the USDC ──►
```

### WeightedHub (`src/WeightedHub.sol`)

The index itself: an EIP-1167 clone of one implementation, which the factory deploys in its constructor, using
OpenZeppelin's upgradeable ERC20 and ERC20Permit (clones skip constructors, so name and symbol are set in
`initialize`). `FACTORY` and `MATH` are immutables of the implementation, so every clone sees them; `MATH` is the
`WeightedMath` the factory was given at construction.

- **State:** `Component[] {address token; uint96 units}` and beside it each component's weight in basis points
  (`uint16[]`), both set at `initialize`. Only `executeRebalance` changes units, and only `setWeights`, which the factory alone calls once a change of
  weights has waited out its notice, changes the weights.
  `units_i` is the recorded amount of component `i` (in that token's own decimals) per whole index token (`1e18`
  shares); times `_scale / 1e18` it is the raw amount backing one whole index token. `_scale` is the streaming fee's
  factor (1e18 = one, lowered by each accrual and by nothing else; no fill resets it, XS-2), beside which `_lastAccrual`
  is the fee's clock (`lastAccrual()`), restarted by every accrual, one that mints nothing included (XS-1). Open
  claims live in `claimOf[account][token]`, their sum per token in `totalClaims[token]`. A pending rebalance is its
  `eta` and keep mask and the quote its start posted: a price per component (`uint128`, zero for a kept one) and a
  tolerance; beside them `proposalCount`, `rebalanceNonce` and `lastRebalance` (creation, then each fill).
- **initialize(name, symbol, components, config, first):** `FACTORY` only, once, under the reentrancy guard. 2 to 200
  components, each with a non-zero token,
  non-zero units within `uint96` and a weight from 1 to `TOTAL_WEIGHT`; the weights sum to `TOTAL_WEIGHT` (10,000),
  and no two components share a token. Anything else is `InvalidComponents`. Fee rates, a referral share or an
  interval outside the hub's own outer bounds are `InvalidConfig`; the factory bounds each more tightly. `first` is
  the creation's own first issue, `FirstIssue {from, shares, to}`: with shares, the initializer ends by issuing them
  to `to`, the ordinary issue below with one difference, that the basket is pulled from `from`, the creator the
  factory names, who approved the index's address before it existed. It is the only time the hub pulls from an
  account other than its caller. The guard matters: a clone reads as initialized while its initializer runs, so
  without it a component that called back could issue or redeem in the middle of the first issue
  (`test_theFirstIssueIsUnderTheGuard`, mutant FB3).
- **issue(shares, to):** computes `ceil(shares × units_i × scale / 1e36)` per component, mints, emits, then pulls each
  component from `msg.sender` and reverts `TransferAmountMismatch` unless the balance grew by at least that amount
  (rejects fee-on-transfer tokens), then sends itself one raw unit of it and reverts `CannotSendOut` unless the whole
  balance is still there, so no deposit enters a leg the index cannot send (RW-8).
  **redeem(shares, to):** computes `floor(shares × units_i × scale / 1e36)`, burns, emits,
  then pushes every component. Neither reads a price.
- **redeemSkipping(shares, to, skipMask):** the same, except each component whose bit is set stays in the index and is
  booked as a claim for `to`, the account that receives every other component (DA-17), before any token moves.
  **claim(token, to)** pays `msg.sender`'s claim on `token` and clears it; **claim(token, to, amount)** pays part of
  it and leaves the rest recorded, for a claim the index can no longer pay whole (CA-S01).
- **startRebalance(keepMask, prices, tolerance)**, **cancelRebalance()**, **cancelRebalance(proposalId)** and the
  two **executeRebalance** overloads: section 3.
- **Views:** `components()`, `componentTokens()`, `componentCount()`, `componentWeights()`, `recordedUnits()` (the units
  a fill's `newUnits` are compared with, without the scale), `config()`, `previewIssue`, `previewRedeem`, `claimOf`,
  `totalClaims`, `pendingStreamingFee()`, `lastAccrual()`, `earliestRebalance()`, `pendingRebalance()`, `currentBar()`,
  `rebalanceQuote()` (the pending proposal's prices and tolerance, empty and zero when it has none),
  `canStartRebalance()`, and `previewRebalance(newUnits)`, which returns the bar, the gain and the amounts a fill of
  those units in this block would settle, and reverts as the fill would, the quote's check included. No function
  values the index. The only prices any function takes or returns are a quote's, the owner's or guardian's own
  (section 3.9).
- **Access:** `issue`, `redeem`, `redeemSkipping`, `startRebalance`, `cancelRebalance` and both
  `executeRebalance` overloads revert `NotInitialized` on anything but an initialized clone; the implementation has
  initializers disabled. A recipient can never be zero, the hub itself or its factory, and that includes a plain ERC-20
  `transfer` or `transferFrom` of shares, since neither could ever move a share on (CR-I01, RT-21). These and `claim`
  share the storage-based `ReentrancyGuard`, whose zeroed slot reads as "not entered" in a clone; the ERC-20 entry
  points are deliberately unguarded.
- **Ether:** none of the hub's entry points is payable, the start and both fills included
  (`test_noRebalanceEntryPointTakesEther`, `test_aQuotedStartTakesNoEther`): nobody is paid for a price, and the hub
  never holds ether.

### WeightedIndexFactory (`src/WeightedIndexFactory.sol`)

- The constructor takes the owner, the guardian (zero means none) and a `WeightedMath` deployed before it
  (`NotAContract` without code), and deploys, with the math's address fixed in it, the `WeightedHub`
  implementation. The math is deployed on its own, which kept the factory's init code under EIP-3860's 49,152 bytes
  when it was split out. The factory stores no price, reads none and depends on no Uniswap contract.
- **Weights.** `proposeWeights(index, weights)`, the index's creator only, on every factory: each weight at least one basis point, all summing to 10,000, one per component (`InvalidWeights`); a new proposal
  replaces the pending one. Anyone applies it with `executeWeights(index)` from `WEIGHTS_DELAY`, 7 days, after the
  proposal to `PROPOSAL_WINDOW` after that (`WeightsNotReady`, `WeightsExpired`), and the index refuses it while a
  rebalance is live (`RebalancePending`). The creator, the owner or the guardian cancels one (`cancelWeights`).
  `pendingWeights(index)` reports it. The index emits `WeightsChanged`; its units follow at the next rebalance.
- **Listing.** `listToken(token)`, owner only, lists a token at once: the token must have code (`NotAContract`), its
  decimals are read and must be at most 18 (`InvalidDecimals`), and it must not be listed already (`AlreadyListed`). A
  listing is a token and its decimals and nothing else. The decimals bound the units an index may start with
  (`maxUnitsOf`); they are read once, and the factory calls no token after that (RT-01). It records the decimals
  (`TokenDecimalsSet`) and whitelists the token (`TokenWhitelisted`). There is no delay: a listing reaches only
  indexes created afterwards, and only wallets the owner approved create one, so a wait guarded nothing an approval
  did not already give the owner. `delist` is owner or guardian; delisting is immediate, keeps the token's decimals,
  and affects only indexes created afterwards. A relisting reads the decimals anew and reaches only indexes
  created after it (`test_aRelistingReachesOnlyNewIndexes`).
- **Creation.** `createIndex(name, symbol, components, params)` and `createAndIssue(name, symbol, components,
  params, shares, to)`, open only to a wallet the owner approved
  (`CreatorNotApproved` otherwise, from `_checkApprovedCreator`, which both call first) and payable for the policy's
  creation fee, with `params` the creator's fee rate, the
  highest platform fee it accepts, the rebalance interval (7 to 91 days), the gate and the listing flag; each component
  a `ComponentSpec {token, weight, units}`: a non-empty name and symbol, 2 to 200 whitelisted components, units in
  `[MIN_RAW_UNITS, maxUnitsOf(token)]` (`UnitsOutOfRange`), weights of at least one basis point summing to exactly
  10,000 (`InvalidWeights`) and no token twice (`DuplicateToken`). The floor, 10,000 raw units, is DA-09's granularity
  rule. The ceiling is `MAX_WHOLE_TOKENS` (1e9) whole tokens per index token at the token's listed decimals, so a
  wei-share backs a negligible amount (RX-5), and never above `MAX_UNITS`, `(2^96 − 1) >> 10`, which leaves a 2^10
  margin below `uint96` for units to grow (V5-L3). The clone is deployed with CREATE2 from a salt over the creator, the
  name, the symbol, every component's token, units and weight, and the config: fee and streaming rates, referral share
  and rebalance interval (LR-05); the gate and the listing flag are not in it. The clone is registered (`isIndex`,
  `creatorOf`, `allIndexes`), announced (`IndexCreated`) and initialized in one transaction; `predictIndexAddress` gives
  the address first. No contract compares the units with the weights: that is the creator's to get right, at the
  app's prices, and the reason only approved wallets create (below). The duplicate check is one pass over
  transient storage. `createAndIssue` then has the clone issue `shares` to `to` in its initializer (`FirstIssue`,
  above; `ZeroShares` for none): creating an index is buying it, and a first issue the creator cannot pay, or a
  component that arrives short or could not leave again, reverts the creation, so no index is left that its
  creator could not back. The two in one call cost about 110,000 gas a component on mock tokens, 13.4M at 125
  components and past the cap at 200 (`test_aCreationWithItsFirstIssueFitsOneTransaction`), so the widest indexes
  are created with `createIndex` and issued afterwards. The first issue's shares and recipient are not terms of the
  index and not in the salt, and the factory itself still calls no token.
- **Approved creators.** `setApprovedCreator(account, approved)`, owner only, takes effect at once and emits
  `CreatorApprovalSet`; `isApprovedCreator(account)` reads it. Neither the owner nor the guardian is approved by being
  a role (`test_onlyAnApprovedCreatorCreatesAnIndex`, `test_onlyTheOwnerApprovesCreators`). The gate answers a cost
  of the rule on units: no rule on units alone can compare the units a creator names with its weights, and an index
  created off its weights carries that distance from its first day and loses it to whoever fills its auctions
  (section 3.7). The gate is the answer: reopening creation is the owner's to decide, and needs another answer to
  that cost first.
  It is read at creation and nowhere else: an approved wallet is bound by the whitelist and the fee caps, it has no
  power over any index's funds, and withdrawing an approval reaches no index that exists
  (`test_aWithdrawnApprovalStopsCreationAndReachesNoIndex`). An index's creator role still moves to any account,
  approved or not, through `transferCreator` and `acceptCreator`, which is how a partner takes over an index the team
  made (`test_theCreatorRoleMovesToAnAccountThatWasNeverApproved`). `acceptCreator` accrues the index's streaming fee
  before it writes the new creator, so what was earned up to the handover is the outgoing creator's (RW-6), and it
  cancels a change of weights the outgoing creator left pending, so no creator's proposal takes effect under the
  next (HK-16, `test_HK16_aHandoverClearsTheOutgoingCreatorsWeights`). On the test networks the same two steps open
  creation to everyone without touching the gate: the owner approves one relay, `script/testnet/OpenCreator.sol`,
  which creates for any caller and offers it the role in the same call, and whose constructor refuses every chain but
  Sepolia, Base Sepolia and a local one.
- **Guardian and ownership.** `proposeGuardian` is owner only (zero removes the role) and replaces any pending change;
  `executeGuardianChange` is permissionless from `GUARDIAN_DELAY` (7 days) for `PROPOSAL_WINDOW`. The owner can cancel
  any guardian change, the guardian only its own removal, never its replacement (XA-61). `isOwnerOrGuardian(account)`
  tells hubs who may start a rebalance, with or without a keep mask, and who may cancel one. The guardian
  `DeployWeighted` installs is the guardian's Safe itself: every guardian call, a start with its quote included, is a
  plain call a Safe can send. Ownership moves in OpenZeppelin's
  two steps and takes effect the moment the new owner accepts: the one admin change with no delay and no guardian veto.
  `renounceOwnership` always reverts. An expired proposal leaves `pendingGuardian` and `pendingGuardianEta` set, so
  `guardianChangePending()` says whether one can still run (DA-16).
- **Pausing mints.** `pauseMinting(index)`, owner or guardian, stops the issue of new shares of a factory index
  (`NotIndex` otherwise), or of every index when `index` is zero; `resumeMinting(index)`, owner only, lifts one or
  the other; `mintingPaused(index)` reports. `feeTerms` answers `allowed` false while either holds, which only an
  issue reads, so the hub reverts `NotAllowedMinter` and is otherwise unchanged: a redeem, `redeemSkipping`, a
  claim, a transfer, a fee accrual and a rebalance go on (`test_aPauseStopsIssuesAndNoExitNorARebalance`). It is the
  brake for an index or a build found to have a fault, in place of an upgrade key. A creation
  with a first issue is stopped with the other issues; `createIndex` is not.
- Neither role can pause an exit, upgrade, set units or weights, or touch funds held by any index.

### IndexZap (`src/IndexZap.sol`)

The user-facing convenience layer. Stateless, ownerless, holds nothing a user is owed between
transactions (a stranger's router leftover that a burn's recipient refused can rest there, RW-9), and,
with the basket builder, the only contract here that knows about Uniswap or the chain's own DEX: its swaps run through
`UniversalRouterSwaps` (`src/UniversalRouterSwaps.sol`), the abstract engine both inherit, which holds the exact-output
buy, the hop-by-hop V3 and one-swap V4 sales, the route checks and the pre-fund-and-sweep payment, and hands what a hop
did not sell to a hook each contract implements; the swap errors are declared once in `IXindexErrors`. The zap types
its calls with `IIndexFactory` and `IIndexHub`, which declare exactly what it calls: `isIndex` on the factory, and
`issue`, `redeem`, the previews, `componentTokens` and `rebalanceNonce` on an index. `IWeightedIndexFactory` and
`IWeightedHub` extend them, so the compiler holds the weighted contracts to that surface.

- `mintWithToken(MintParams{index, expectedNonce, tokenIn, maxAmountIn, shares, legs, to, deadline, referrer})` and
  `burnToToken(BurnParams{index, expectedNonce, shares, tokenOut, minAmountOut, legs, to, deadline})`: route endpoints
  validated, per-leg limits, balance-measured accounting, shortfalls reverted, `issue` as the final interaction of a
  mint. The leg whose component is already the mint's `tokenIn` or the burn's `tokenOut` carries no swap and honours
  its own limit too (DA-15). `burnToTokenWithPermit(BurnParams, v, r, s)` runs the same checks before the permit, and
  `mintWithTokenPermit(MintParams, v, r, s)` does the same for a `tokenIn` with an EIP-2612 permit, USDC among them;
  a permit is tried, never required, so one already submitted is accepted.
- **USDC and USDT only.** `tokenIn` and `tokenOut` must be the zap's `USDC` or `USDT`, construction arguments the
  deploy script resolves from the chain's address book, or the call reverts `NotAStable` before anything moves; the
  basket builder's `buy` and `sell` take the same two. No entry point is payable, and the zap holds no `WETH` and
  takes no ether (`audits/retired/zap-ether.md`). The pass-through leg is then a stablecoin the index holds itself.
- **One venue per leg.** A `MintLeg` or `BurnLeg` carries exactly one non-empty route, a packed `v3Path`, a
  `PathKey[] v4Path` or a `localRoute` through the chain's own DEX (PancakeSwap's Infinity Universal Router on BNB
  Chain, Aero's Metarouter on Base, none on Ethereum; `docs/design/chain-venues.md`), or `BadRoute(i)`; all
  empty is valid only for the pass-through leg. The chain's DEX is fixed per deployment and its router is no valid
  recipient; its legs keep every rule below, pre-funded, swept in the same call, measured as balance changes, sold one
  hop at a time. A V4 route must be hookless (`hooks` zero and
  `hookData` empty), which also rules out the dynamic-fee flag. `address(0)` is native ether and may appear only as an
  intermediate; the zap has no `receive()`, so no swap can send it ether.
- **Every command is the zap's own.** Each swap is one `execute(commands, inputs)` built here, and nothing a caller
  supplied is forwarded, because the router's command set includes `TRANSFER` and `PERMIT2_TRANSFER_FROM`. The commands
  and V4 actions are declared with their input layouts in `src/libraries/`. The zap never encodes a swap amount of
  zero, which the pinned V4 router reads as "the full debt" (CR-I05).
- **Pre-fund and sweep, not Permit2.** The zap sends the router what a leg may spend and appends `SWEEP` back to itself
  in the same `execute`, so no allowance survives a call. The pre-fund is the operative bound on a leg's spend, because
  the pinned V4 router does not hold an exact-output route that revisits `tokenIn` to its `amountInMaximum` (upstream
  v4-periphery #564; CR-I06, CR-I14). After a mint leg, `ShortFill` checks the component balance gained against what
  the index needs, since the pinned V4 periphery does not check exact-output delivery.
- **Burn legs.** A V3 leg is swapped one hop at a time, each hop's unsold input going to the recipient; a V4 leg is one
  action, where an intermediate partial fill reverts the leg (CR-I07). What a hop returns is measured as what its sweep
  brought back, a stray router balance included, so a stray can never revert a burn by underflow (CR-L02). The
  router's balance before the pre-fund tells the stray from the hop's unsold input: the zap offers both to the
  recipient in one transfer and, if the token refuses it, sends the unsold part alone and keeps the stray, so a
  stray cannot revert the burn of a recipient the token will not pay either (RW-9). A swap whose pre-fund lowers
  the balance it is about to be measured against reverts `SharedBalance`: two addresses write that ledger (RW-10).
  Each leg sells what the redeem delivered, measured as the zap's balance change rather than read off `previewRedeem`,
  so a component paying less than it was sent is sold as it arrived and the zap's own tokens never are (A1a-05).
- `expectedNonce` is the index's `rebalanceNonce` when the legs were quoted, checked on entry and, for a mint, again
  right before `issue`, so a rebalance in between reverts with `StaleRebalanceNonce` instead of buying another basket.
  Recipients: zero, the zap, the index, the router, the PoolManager and the factory are refused (RT-21). The zap
  never calls `redeemSkipping` (the claim would be booked to the zap) or `executeRebalance`.
- **Pinned to Universal Router 2.0.0** (`0x66a9893cC07D91D95644AEDD05D03f95e1dBA8Af`), not the 2.1.x line, whose
  command inputs carry an extra per-hop price array; `POOL_MANAGER` is read from the router's own `poolManager()`.
- **Scale.** The zap costs 265k to 430k gas per component (v3's fork measurement at 20 components, CR-I08), so
  EIP-7825's 2^24-gas cap stops it at 39 to 63 components; the app offers it up to about 35. Larger indexes, and coins
  without a route (most Wormhole copies, Tether Gold, Ondo's stocks), are minted and redeemed in kind, through
  `MintRequests`, or through the basket builder.

### BasketBuilder (`src/BasketBuilder.sol`)

The zap's stateful sibling, for the basket one transaction cannot swap: the legs are bought over
several calls into an escrow the caller owns here and issued in one, and selling mirrors it. Ownerless, no upgrade,
nothing to configure, and nobody else needed: no filler.

- **State:** `escrowOf[user][token]`, and `totalEscrow[token]`, the sum of every user's escrow of a token. A token in
  an escrow moves on its owner's call alone: into an issue, a sale or a withdrawal.
- `deposit(token, amount)` credits the balance increase it caused, so a fee-on-transfer token credits what arrived,
  and a transfer that delivered nothing reverts `TransferShortfall` (CA-R2-16);
  `withdraw(token, amount, to)` debits first and then transfers, `amount` 0 meaning the whole escrow, and `to` cannot
  be the token itself (CA-R2-15).
- `buy(BuyParams{index, expectedNonce, shares, tokenIn, maxAmountIn, components, legs, deadline})` pulls the whole
  `maxAmountIn` (refusing a fee-on-transfer currency), buys each named component up to what `previewIssue(shares)`
  needs beyond the escrow through the engine, credits the escrow, keeps the basket's own `tokenIn` out of the refund,
  and refunds the rest. A component the escrow already covers is skipped; a stale quote reverts
  `StaleRebalanceNonce`. About 35 legs fit a call.
- `mint(index, shares, to, referrer, deadline)` debits exactly `previewIssue(shares)` of every component, approves
  the index for that much and no more, and issues; a leg short of it is named by `InsufficientEscrow`, so one more
  buy completes a basket a rebalance changed. A gated index issues only to its creator or a `to` its creator allows.
- `redeem(index, shares)` pulls the shares, redeems them here and credits each component's balance increase.
  `sell(SellParams{tokenOut, minAmountOut, tokens, amounts, legs, to, deadline})` debits each named leg, sells it
  through the engine or, when it is `tokenOut`, counts it toward the payout against its leg's minimum (DA-15), credits
  what a hop did not sell back to the escrow (`Unsold`), measures the payout as its `tokenOut` balance change and pays
  `to`, refusing a fee-on-transfer payout.
- **Invariant:** for every token the builder's balance covers the sum of the escrows, `totalEscrow`, since every
  credit is a measured arrival and every debit precedes the transfer it pays for; what strangers send stays, as in
  `MintRequests`. Only the token's issuer can break it, by taking part of the builder's balance. While it is broken,
  a deposit, a buy or a redeem that would credit that token reverts `Underbacked`, so a newcomer's coins never pay an
  earlier escrow; what is left still leaves, first come, first served (CA-H2, as RX-8 in the hub). A leg that is the
  paying stablecoin itself is checked again once the call's refund has left.
  This assumes one ledger behind one address: a swap measured across two addresses of one ledger reverts
  `SharedBalance` (RW-10), and a redeem of an index naming both would be credited twice, so such a token is never
  listed.
  Recipients are checked as the zap's, plus any index (RT-21); every entry point shares one reentrancy guard; it never
  calls `redeemSkipping` or `executeRebalance`. The widest basket, 200 legs, fits six buys and one mint under EIP-7825
  (`test/BasketBuilder.t.sol`, on mock pools).

### MintRequests (`src/MintRequests.sol`)

An ownerless escrow for people who hold a stablecoin and want shares without swapping a basket, or the reverse. A
requester escrows USDC or USDT for at least `minShares` shares of a factory index (`requestMint`), or shares for at
least `minOut` of a stablecoin (`requestRedeem`), fillable until a deadline at most `MAX_REQUEST_DURATION` (30 days)
away. Anyone fills by sending the requester what they asked for, and takes the escrow; the requester cancels at any
time, and anyone refunds the escrow to the requester after the deadline. It is how a wide index is bought with
USDC: a filler assembles the basket, wrapped legs included, and bridges on its own account. The keeper in `keeper/`
fills requests at their limits (`fillMint`, `fillRedeem`, and several at once with `fillBatch`, which passes a
seller's shares to a buyer and trades one basket for the difference), and anyone else may.

The contract reads no price: the requester's own limit is the valuation, and the app suggests it. Three rules keep the
escrow exact:
- An escrow is the balance increase its request caused, so a USDT fee switched on at any time can never leave the last
  refund short.
- A fill must raise the requester's balance by at least the limit, measured where it lands, so a fee comes out of the
  filler's delivery rather than the requester's limit.
- Each request is closed before any token moves.

Two rules tie a fill to what was priced. A request records the index's `rebalanceNonce`, and a fill reverts
`StaleRebalanceNonce` once the index has settled a rebalance, since the limit was set on another basket; `cancel` and
`refund` read no nonce, so the escrow always comes back (RW-2). And a filler may name the request it priced:
`fill(id, amount, expected)` reverts `RequestChanged` unless the hash of the request behind `id` is `expected`
(`requestHash`), which covers a re-org or a front-run that puts another request behind the id; `fill(id, amount)` is
for a caller that reads the request in the same call, as the keeper's executor does (RW-7). Reading it there is not
enough alone, so the executor also compares what it read with the hash its keeper priced (CA-M6).

A request records the nonce the index reads when its transaction lands, which need not be the one its requester
priced. `requestMint(..., expectedNonce)` and `requestRedeem(..., expectedNonce)` name that nonce and revert
`StaleRebalanceNonce` after a settlement, before anything is escrowed; the unbound two stay for a caller that does
not price a basket (CA-M1).

`totalEscrow[token]` is the sum of the open escrows in a token. A request is taken only while the contract's balance
covers it: after an issuer destroyed part of the balance, a new deposit would pay the earlier requests, so it reverts
`Underbacked` until the balance is whole again (CA-H2, as RX-8 in the hub).

Fillers pay requesters directly, the contract never calls `approve`, and every entry point shares one reentrancy
guard. A deposit that could not be paid back out, as from an address Tether has blacklisted, is refused (SA-01).
Nothing is configurable, so tokens sent outside a request stay there. `test/MintRequests.invariant.t.sol` holds the
balance of each token at exactly its open escrows plus donations, under any order of requests, fills, cancels, refunds,
donations and Tether's fee switch.

### PathLib (`src/libraries/PathLib.sol`)

Decodes Uniswap V3 packed paths (`token(20) | fee(3) | token(20) ...`): shape check, first token, last token. V4 routes are typed `PathKey[]` and need no decoding.

## 3. Rebalancing without a price

An index holds amounts of coins, and a weight is a share of value, so bringing the units back to the weights takes
someone who knows what the coins are worth. That someone is the executor, never the index: the executor names the units
each component is to have, and the index judges them on units first. No contract reads a price: not a Chainlink
feed, a pool's price or Pyth (`test_A713_noContractReadsAPrice`, `test_noContractNamesPyth`), so no feed can block an
exit, misprice a mint or set a rebalance's terms. A price enters in one place, and there it can only refuse a fill
the rule accepts: the quote every start posts, the owner's or guardian's own figures, fixed at the start (section
3.9). Sections 3.2 to 3.8 are the rule on units, which stands whatever a price says. The spec is
`docs/design/rebalance.md`.

Notation: `u_i` a component's recorded units, `v_i` the units the executor names for it, `w_i` its weight (basis points
on chain, summing to 10,000), `σ` the index's scale after the settlement's own accrual (1e18 = one),
`S = totalSupply()` in the settling block, and `e` the seconds since the auction opened. A leg's change `x`, its score
`L`, the gain, the bar, `MAX_TURNOVER` and `MAX_GROWTH` are fractions held to 18 decimals (`W = 1e18`). `⌊ ⌋` rounds
toward minus infinity and `⌈ ⌉` up.

### 3.1 Start, notice and auction

`startRebalance(keepMask, prices, tolerance)` is the one start, for the factory's owner or guardian only
(`Unauthorized` otherwise, R16), and every start posts its quote (section 3.9). The first start of an index waits out
its own rebalance interval, 7 to 91 days chosen at creation, from the creation; every later one waits
`MIN_REBALANCE_INTERVAL`, a week, from the last fill, with a keep mask or without, under any quote
(`RebalanceTooSoon(earliest)`, `earliestRebalance()`). A start is refused while a proposal is pending or in its
auction (`RebalancePending`). So a sliver settled at an auction's last second, or under a quote that refuses every
real trade, holds the index off its weights for a week and no longer, and the guardian can renew a keep around a
frozen component a week on (XS-3, RW-3; `test_aFillStartsOnlyTheMinimumInterval`,
`test_theOwnerOrGuardianRestartsAWeekAfterAnyFill`, `test_RW3_aSliverUnderAQuoteHoldsTheRolesOffAWeekNotAQuarter`).
The mask must fit the components and leave at least two moving (`InvalidKeepMask`, V5-L2), since one moving component
alone has nothing to trade against. The start stores `eta = now + REBALANCE_DELAY`, the mask and the quote, and emits
`RebalanceStarted` and `RebalanceQuoted`. It is a plain call: it takes no ether, reads no price and calls nothing on
any component. Anyone could once start an index without a quote after its interval had passed
(`audits/retired/quoted-rebalance.md`).

`REBALANCE_DELAY` is 2 hours. The notice is for executors to prepare, not for holders' exits: the units a fill settles
at are named at the fill, so nothing a holder would leave over is fixed at the start. The auction runs from `eta` to
`eta + AUCTION_DURATION` (4 hours), the twenty halvings of its bar (section 3.5). Nothing on chain waits for a market to
be open: an executor that cannot value a coin leaves it alone, naming its units unchanged, and trades the rest.

`cancelRebalance()`, owner or guardian, clears a pending proposal, whichever it is when the call lands.
`cancelRebalance(proposalId)` clears it only if it is still the index's latest proposal, and reverts `StaleProposal`
otherwise: a Safe uses it, since its transaction lands long after its signers read the proposal, when the other role
may already have replaced that one with a start of its own (CA-S02). After a cancel, or once an auction has expired
unfilled, either role may start again at once: nothing holds them off, and nobody else starts (R15, VR-04, XA-02 and
XA-16 are re-targeted to that). `canStartRebalance()` answers whether the roles may start now, false on an
uninitialized clone (DA-22). The six states this makes (uninitialized, interval, open, notice, auction and expired),
every action from each and the exact second of every transition are tabulated in
`docs/design/rebalance-state-machine.md`, and `test/WeightedHub.states.t.sol` takes every cell.

### 3.2 The rule

`executeRebalance(newUnits, data)` settles the pending rebalance at the units its caller names, one entry per component
in component order. They are recorded units: like the ones they replace (`recordedUnits()`), they carry the index's
scale. The arithmetic is `WeightedMath.settlement`, which the hub reaches by STATICCALL; it is pure, and no price
enters it. A fill is accepted when every leg is inside its unit caps (section 3.4) and its weighted gain clears the
auction's bar (section 3.5):

```
x_i  = ⌊(v_i − u_i) · W / u_i⌋                                    a leg's relative change in units
L(x) = ⌊(30·x·W³ − 15·x²·W² + 10·x³·W − 9·x⁴) / (30·W³)⌋          x − x²/2 + x³/3 − 3x⁴/10, divided once
gain = ⌊Σ w_i · L(x_i) / 10,000⌋ ≥ bar(e)                         or GainBelowBar(gain, bar)
```

A leg left alone has `x = 0` and scores nothing. So a fill that changes nothing has no gain, and since the bar never
reaches zero, none can restart the rebalance interval for free (V5-L2,
`test_V5L2_aFillThatChangesNothingCannotRestartTheInterval`); no minimum trade is needed. On an index with less than
one whole share the settlement reverts `NothingToRebalance`: an empty index has nothing to trade, a dust one trades
for nothing, and nobody moves either's units that way (R14, XA-27, `test_R14_XA27_anEmptyIndexDoesNotRebalance`;
RW-1, `test_RW1_oneWholeShareIsTheLeastSupplyThatRebalances`). A fill of a proposal whose start posted a quote must hold
the quote as well (section 3.9).

### 3.3 Why it is safe

`L(x) ≤ ln(1 + x)` on the capped range `[−0.2, 1]`. Above zero the logarithm's series alternates with shrinking terms,
so stopping after `−x⁴/4` is a lower bound, and `−3x⁴/10` is lower still. Below zero every term of the series is
negative, and the terms after `x³/3` sum to at most `3x⁴/10` while `|x| ≤ 0.2`. The margin is thinnest at the turnover
cap: `L(−0.2) = −0.2231467` against `ln 0.8 = −0.2231436`, three millionths. So `L` may not be replaced by anything
that can exceed the logarithm on the capped range, and the caps may not be widened past the range the lemma covers. Two
results follow (the spec, section 3):

- **An accepted fill never lowers the weighted product of the units.** `Σ w_i · ln(v_i / u_i) ≥ Σ w_i · L(x_i) ≥ bar >
  0`, so `Π v_i^w_i ≥ e^bar · Π u_i^w_i`, with the weights as fractions summing to one. That product is the invariant
  of a constant-weight pool.
- **At any prices whatever, the index is worth at least `e^(bar − D)` times what it was.** Take any positive prices.
  Let `f_i` be component `i`'s share of the index's value at them before the fill, and `D = Σ w_i · ln(w_i / f_i)`,
  which is zero when the index sits on its weights at those prices and positive otherwise. The bound follows from the
  weighted inequality of arithmetic and geometric means. Nobody has to say what the prices are: it holds for every set
  of them at once.

So an index that sits on its weights at the market's prices cannot lose value to any fill. Off them, the most a fill
can take is the distance `D`, which comes out of the holders' value (section 3.7 has its size). And whoever
fills, and however, the holders own at least what a fee-less constant-weight pool with the same weights would hold. The
rounding keeps both results: `x` and `L` round down and the logarithm grows with `x`, so a leg's computed score is at
most `ln(v_i / u_i)`, and the gain is floored once more.

What checks it:
- The lemma: by hand, and again in exact rationals by `test/vectors/proofs.py` (standard library only), which also
  checks that `x` and the score round down inside the lemma's range, every second of the bar, and that the amounts keep
  the backing.
- The two results: by hand, in the spec.
- That the contract computes exactly this rule: the exact model (`test/vectors/settlement.py`) and its 455 vectors,
  replayed word for word by `test/WeightedMath.vectors.t.sol`.
- The bound on the weights: `testFuzz_R04_onItsWeightsNoFillTakesValue`, any units, any second. Off them:
  `test_aLoneExecutorKeepsAtMostTheDistanceFromTheWeights`, the greediest fill at the auction's last second.
- The Halmos harness (`test/WeightedMath.halmos.t.sol`) states the integer properties; Halmos has not been run on it.

### 3.4 The unit caps

```
lowest_i  = ⌈u_i · (1 − MAX_TURNOVER)⌉          MAX_TURNOVER = 0.2: a leg keeps at least four fifths of its units
highest_i = u_i + ⌊u_i · MAX_GROWTH⌋            MAX_GROWTH = 1: a leg at most doubles
kept:       lowest_i = highest_i = u_i
```

A `v_i` outside `[lowest_i, highest_i]` reverts `LegOutOfBounds(i, v_i, lowest_i, highest_i)`, and one above the 96 bits
the hub records reverts `SafeCastOverflowedUintDowncast(96, v_i)`, in the preview as in the fill (RX-61). The caps count
units, never value, so nothing a market does can widen them, whatever the executor offers (V5-M2,
`test_V5M2_aFillTakesAtMostAFifthOfALegsUnits`, `testFuzz_V5M2_noFillTakesMoreThanAFifthOfALeg`; RX-15,
`test_RX15_aFillAtMostDoublesALeg`). They also keep every `x` inside the range where `L` is below the logarithm, and
they keep units above zero. `WeightedMath`'s `MAX_TURNOVER` and `AUCTION_DURATION` equal the hub's
(`test_theMathConstantsAreTheHubs`).

### 3.5 The auction: bar(e)

```
bar(e) = ⌈BAR_MAX · (2H − e mod H) / (2H · 2^⌊e/H⌋)⌉          BAR_MAX = 0.5, H = BAR_HALF_LIFE = 12 minutes
```

The bar starts at a half, halves every twelve minutes along a straight line within each, and rounds up, towards the
holders. After the twenty halvings of the four-hour auction it ends at 476,837,158,204 in 1e18ths, 4.77e-7 of the
index. It never reaches zero. `currentBar()` returns it, and 0 outside an auction
(`test_theBarHalvesEveryTwelveMinutesRoundedUp`).

- It starts above what any trade offers. Only a gift clears the first second: a fill that adds about three quarters
  or more to every component, and takes nothing. Doubling every one scores `L(1) = 0.5333`, and the score peaks a
  little before that, `L(0.9) = 0.5412`, since it runs under the logarithm (`test_onlyAGiftClearsTheBarsFirstSecond`,
  CA-S07).
- It falls about 1.1% of itself per block, so the price of a fill is found to a hundredth of what is at stake.
- **The bar is on the whole index's gain, not a premium on what is traded.** With the executor choosing the trade, a
  premium on the traded amount is won by the smallest trade: the first profitable fill would move a sliver, restart the
  interval and leave the index where it was. A bar on the whole index's gain can only be paid out of the whole distance
  from the weights, so the first fill that can afford it is the one that closes that distance.
- **A fair price needs a bidder; safety does not.** The distance `D` is the prize. Executors compete by filling
  earlier, at a higher bar, which leaves more with the holders. With an honest executor bidding, the team's keeper
  first, the holders keep the distance less the executor's costs. With none, a lone executor waits for the last second
  and takes it, out of the holders' value. Competition decides how much of the distance the holders keep; section 3.3
  bounds what they can lose either way.

### 3.6 Settlement

Each leg's amount is its change in required backing at the units named, rounded the holders' way on its own:

```
shrinking, v_i < u_i:   out_i = ⌊S · (u_i − v_i) · σ / 1e36⌋
growing,   v_i > u_i:   in_i  = ⌈S · (v_i − u_i) · σ / 1e36⌉
left alone, v_i = u_i:  nothing moves, and the component is not read
```

Every rounding goes against the executor: a leg's change and its score round down, the gain rounds down, the bar and
the lower cap round up, an amount rounds down when it leaves and up when it comes back. The amounts come from supply
and units alone, so the index never pays out rounding dust or a donation (SA-07).

In order, `executeRebalance`:

1. accrues the streaming fee, when the index charges one (asking the factory's `feeTerms` who receives it);
2. checks that an auction is open (`NoPendingRebalance`, `RebalanceNotReady`, `RebalanceExpired`);
3. has `WeightedMath` check the units named and compute the amounts at `S` and `σ` in this block: one entry per
   component (`LengthMismatch`), a supply of one whole share or more (`NothingToRebalance`, RW-1), each leg's caps in
   component order
   (`LegOutOfBounds`, then the 96-bit limit), then the gain against the bar (`GainBelowBar`), and last, when the
   proposal's start posted a quote, the quote (`BelowQuote`, section 3.9);
4. for the bounded overload, checks `maxAmountsIn` (`RebalanceMovedOn`);
5. reads what the index holds of each component that sends or receives something, and of no other, not even its
   balance (DA-14);
6. writes the new units, notes whether the rebalance had a keep mask, bumps `rebalanceNonce`, sets `lastRebalance`,
   clears the proposal and emits `Rebalanced` with the bar, the gain, the units and the amounts;
7. sends each `out_i` to `msg.sender` and calls `IRebalanceExecutor.onXindexRebalance(amountsOut, amountsIn, data)` on
   it, so only a contract can execute;
8. requires, for every component that moved, a balance of at least the larger of `⌊S · v_i · σ / 1e36⌋ + totalClaims`
   and what it held before, less `out_i`, plus the whole of `in_i` (`RebalanceUnderfunded`), and, for every component
   it bought, that it can still send that token, a one-unit transfer to itself, measured (`CannotSendOut`, RX-12).

Surplus the index already held, from rounding or a donation, therefore stays with the holders instead of paying for
part of the fill (R21, XA-28).

The amounts are recomputed from `totalSupply()` in the settling block, and issue stays open through the auction, so
anyone can enlarge a fill with a dust issue after an executor's simulation. `executeRebalance(newUnits, data)` settles
whatever the supply then requires; the callback's arguments are authoritative.
`executeRebalance(newUnits, data, maxAmountsIn)` takes one bound per component (`LengthMismatch` otherwise; an empty
array is the unbounded fill) and reverts `RebalanceMovedOn` when the index needs more than the caller will deliver
(DA-13, `test_DA13_aMintBeforeTheFillMovesItPastTheBound`). `previewRebalance(newUnits)` returns the bar, the gain and
the amounts a fill of those units in this block would settle, after the accrual the fill would make, and reverts as
the fill would (`test_previewMatchesTheFill`).

### 3.7 What a fill can take

**On its weights, nothing.** Whatever units an executor names and whatever the prices, a fill of an index that sits on
its weights at the market's prices leaves it worth at least what it was.

**Off them, at most the distance, and a lone executor keeps it.** The spec's example (section 6): an index of ETH 50%,
BTC 30% and USD 20%, with ETH up 25%, is 0.62% of its value from its weights. The fair fill, the one that puts it on its
weights, has a gain of 0.6201%, which the bar reaches 4,618 seconds into the auction; executors who compete fill near
there, and the holders keep the distance less the executors' costs. A lone executor that waits for the last second keeps
0.6166% of the index, and no more (`test_aLoneExecutorKeepsAtMostTheDistanceFromTheWeights`). In an ordinary week the
distance is 0.3 to 0.6% of an index, up to about 1.8% after a week in which a tenth of the index halved, and 5.0% in one
fill after one coin of two doubled. It comes out of the holders' value: it is what a fee-less constant-weight pool loses
to arbitrage. So a fair price needs an executor bidding, the team's keeper first, where a price feed gave one whoever
filled. Without a bidder, nothing on chain makes the price fair. The quote every start posts caps what a lone executor
keeps at its tolerance of what it trades, counted at the quote's prices, which are fixed at the start: an accepted fill
can cost the index the tolerance and the market's move since the start on top (section 3.9, CA-M5). An index created off
its weights carries its distance from its first day. On units alone its creator could take it by filling its own auction
at the last second: 15.5% of a 50/50 index created 90/10 by value in one fill, at the worst a fifth of an index per
fill. The creator starts no auction, and every fill is held to the roles' quote, which bounds that to the tolerance,
plus the market's move since the start. No contract can compare units with weights without a price, so only wallets the
factory's owner approved create an index (section 2): the team creates on the weights, at the app's prices, and the app
shows an index's coins against its weights (`docs/known-limitations.md`).

**On units, no price can be wrong.** The rule reads none, so there is none to forge or to stop; the quote beside it
can only refuse (section 3.9). What is left is a coin that turns worthless and free to mint, by its issuer or
through a forged bridge message. The caps and
the gain rule bound what it draws: a coin at 10% of an index, at most 5.8% of the other components per fill, at most
once every `MIN_REBALANCE_INTERVAL`, until the guardian keeps it (section 3.8).

**Why the caps count units, not value (V5-M2).** A cap in value needs prices, and the index has none. Counted in
units, a fill sends out at most a fifth of each component and at most doubles one, whatever anything is worth. A value
cap must not come back.

**One fill may not land on the weights.** The caps bound a fill, and `L` is a little under the logarithm, so the last
few percent are not worth an executor's while. In the spec's simulation of the executor's best fill (20 equal coins,
each moving 11% a week on its own) the index lands 96% of the way to its weights; after a quarter's drift (each coin
moving 40%) the caps bind and one fill goes about half the way. The next rebalance takes the rest.

**A fill near the weights can be forced.** When the distance is under an executor's costs, nobody honest fills, and
anyone may fill at the last second with a gift of at least the bar's floor, 4.77e-7 of the index, restarting the
interval. It costs the filler, pays the holders, and delays the next start by `MIN_REBALANCE_INTERVAL`, a week.

### 3.8 Keep mask and known limits

A kept component must keep its units exactly: both its caps are its current units, so no fill of that rebalance may
move it. Only the owner or guardian can pass a mask. It is the guardian's answer to a coin being minted without limit,
and to a component that is paused or blacklists the hub. An executor needs no mask to leave a component alone: it names
that component's current units. Either way, a component that neither sends nor receives is not transferred and not
read, not even its balance, so a fill works around one whose `transfer` or `balanceOf` reverts, or whose contract no
longer answers at all (`test_R08_DA14_RT01_aComponentLeftAloneIsNotRead`). The limits:

- **A collapsing coin is still bought.** Fixed weights keep buying it, at most doubling its units per fill (RX-15).
  Units beyond `uint96` stop the fill rather than wrap (`test_V5L3_RX61_unitsBeyondUint96StopTheFill`), until the
  guardian keeps the coin (V5-L3). A two-component index cannot keep one, since a mask must leave two moving.
- **An index one holder owns can be walked.** Each fill must gain, and a fill's cost is paid into the index. An index
  under one whole share does not rebalance at all (RW-1), since there a gain cost nothing. From one share up, whoever
  holds the whole supply pays every fill to itself, so it can still move the units off the weights over several
  intervals, its basket locked in the index. A later minter deposits at those units, in kind and fairly, and the next
  auction pays the distance to whoever fills first. The app shows an index's components against its weights before
  it offers a mint, and a request in `MintRequests` fills only at the basket it was made on (RW-2).

### 3.9 The quote

Every start posts a quote: `startRebalance(keepMask, prices, tolerance)`, the one start there is, for the factory's
owner or guardian only (`Unauthorized` otherwise), under the clock and keep-mask rules of section 3.1. The
quote was once optional, and anyone could start without one (`audits/retired/quoted-rebalance.md`).

- `prices`: one per component, in component order (`LengthMismatch` otherwise). Each is the price of one raw unit of
  the token in any one unit of account, from 1 to 2^128 − 1 for a component the mask leaves moving; only their ratios
  matter. A kept component's entry is ignored and recorded as zero.
- `tolerance`: how far under the quoted value a fill may bring in, 1e18 = 100%. It must be under 1e18. A price out of
  range or a tolerance of 1e18 or more reverts `InvalidQuote`.
- The start emits `RebalanceQuoted(proposalId, prices, tolerance)`, and `rebalanceQuote()` returns the pending
  proposal's prices and tolerance, empty and zero when no proposal is pending. An expired proposal keeps its quote
  until the next start writes over it.

A fill of that proposal must clear the bar as any fill does, and must also bring in, at those prices, at least
`1 − tolerance` of the value it takes out:

```
valueOut = Σ p_i · (u_i − v_i)      over the legs that shrink
valueIn  = Σ p_i · (v_i − u_i)      over the legs that grow
valueIn ≥ ⌈valueOut · (1e18 − tolerance) / 1e18⌉          or BelowQuote(valueIn, floor)
```

The check is `WeightedMath.quoteCheck`, exact in integers, with the floor rounded up, against the executor. It runs
after the settlement's own checks, in `previewRebalance` as in the fill. A component whose units do not change counts
for nothing, whatever its price.

**The index still reads no price.** No feed, no oracle, no pool: these prices are the caller's, a governance input
fixed at the start. The quote is the one place a price enters a contract, and it enters only to refuse.

**It can only tighten.** A fill must pass both checks, so a quote that is wrong, stale or hostile can stop its own
proposal from filling, which a cancel already can, and can make no fill worse than the bar alone allows
(`test_aQuoteOnlyRefusesWhatTheBarWouldAccept`, `test_aWrongQuoteStopsItsProposalAndNothingElse`). A compromised
owner or guardian gains nothing over funds from it. One thing it can do that a cancel cannot: a quote that refuses
every trade worth making still passes a fill that shrinks no leg, so the role that posted it can settle a sliver.
Since every fill restarts `MIN_REBALANCE_INTERVAL` alone, that holds the index for a week and no longer (RW-3,
closed).

**What it buys.** An executor alone at the auction's last second keeps at most `tolerance` of what it trades,
counted at the quote's prices, where on the bar alone it keeps the index's whole distance from its weights (0.48% of
an index after one coin of four rose a quarter, 5.0% after one coin of two doubled). The quote's prices are fixed at
the start, so after the market moves an accepted fill can cost the index the tolerance and that move on top, never
more than the bar allows (CA-M5). In `test_aQuoteCapsWhatALoneExecutorKeeps`, with the market's prices posted and
half a percent of tolerance, the fill that kept 0.6166% of the index is refused and the most a fill keeps is under
0.06%. Creators gain no power from it: the prices are the owner's and the guardian's alone.

**Its limits.**

- It ends with its proposal: the next start posts its own, and a fill is judged by that alone
  (`test_aQuoteEndsWithItsProposal`, `test_aSecondQuoteReplacesTheFirst`).
- A quote is hours old by the time the auction ends, so its tolerance has to cover the market's move over about six
  hours, or nothing fills and the proposal expires.
- The roles' Safes sign prices for every rebalance of every index, weekly to quarterly. An index whose owner and
  guardian start nothing does not rebalance; no funds are at risk, and holders mint and exit throughout.
- Ondo's stocks are quoted at their share's price times their sValue, and Coinbase's stock tokens at their share's
  price times `multiplier()`: whoever prices a quote reads those, since no contract does.

It is modelled on Reserve's Index DTFs, where governance sets each token's price range at a start and no contract
reads an oracle; here it sits on top of the rule that needs no price. Pyth's feeds cover part of what the lists hold
(265 of Base's 478 stocks), serve stocks in US hours only and need a paid plan for every fill, and no provider prices
all of the lists, which is why the owner chose it. The keeper reads `rebalanceQuote()` and names units
that hold it. The exact
model's `quote_floor` (`test/vectors/settlement.py`) generates the 77 vectors under `quotes`, which
`test/WeightedMath.vectors.t.sol` replays, and `test/WeightedHub.quote.t.sol` holds the hub's ten tests.

### 3.10 Pyth's check (retired)

In the retired Pyth-checked build a fill the units accepted was also valued at Pyth's prices of the last fifteen
seconds, through a price reader the factory deployed (`PythPrices`), and refused under a tolerance that rose to 2%
over the auction (`BelowOracleValue`); a creation was held within 5% of its weights at those prices (`OffWeights`).
Both went when the quote became every start's (`docs/design/pyth-check.md`, kept as history, and
`audits/retired/quoted-rebalance.md`, which names every test that went and what replaced it). No contract reads Pyth
now (`test_noContractNamesPyth`).

## 4. Accounting

Invariant, for every component, forever:

```
token_i.balanceOf(index) >= floor(totalSupply × units_i × scale / 1e36) + totalClaims[token_i]
```

with `units_i` as recorded and `scale` the streaming fee's factor. Ceil-on-issue and floor-on-redeem mean rounding drift is at most one raw unit per call and leg, and an accrual's
integer scale leaves at most `supply · units / 1e36` raw units more, all in favour of the remaining holders. A claim is recorded only for an amount that stayed in the index, and because `floor(a) + floor(b)
≤ floor(a + b)`, burning shares always frees at least that much required backing, so claims never dilute anyone. A
rebalance moves each leg's change in required backing rounded the holders' way (SA-07), and its post-check is the
invariant with the new units plus the whole of `amountsIn` on top of what the index held. Nothing is computed from
balances, so there is no share price to manipulate and no first-depositor attack; donations only add surplus that no
holder can redeem and no executor can use.

**Fees.** Every conversion of shares into an amount of a component goes through one private helper,
`_backing(shares, units, scale, rounding) = mulDiv(shares, units · scale, 1e36, rounding)`: issue, redeem, the
settlement and its backing check. The fees are paid in shares. `issue(shares, to, referrer)`
pulls the basket for `gross = ceil(shares · 10,000 / (10,000 − fee))`, mints `shares` to `to` and `gross − shares` to
the recipients; `redeem` burns `shares`, mints `floor(shares · fee / 10,000)` to the recipients and pays the backing of
the rest, rounded down. `fee` is the creator's rate plus the platform's, both in `config()` and fixed at creation. The
recipients come from the factory's `feeTerms(index, to)` at each call: the index's creator, who can hand the role on,
and the platform recipient of the moment; a referrer named at mint takes `referralShareBps` of the platform's part,
rounded down, unless the index is gated and the gate would refuse it as `to` (AU-1). A recipient that could not hold shares is replaced, so no fee can block a mint or an exit
(`test/WeightedHub.fees.t.sol`). The streaming fee is the `scale`: a yearly rate, the creator's (0
to 500 bps) plus the platform's (0 to 100 bps), accrues in shares before every issue, redeem and settlement, and on
`accrueFees`, as `supply · f / (1 − f)` shares for `f` the rate times the elapsed part of a year, and the scale every
share's units carry falls by `supply / (supply + minted)`, both rounded down. The previews and `components()` report
at the scale an accrual now would leave (`pendingStreamingFee`). A settlement works on the recorded units and moves
each leg's backing at the scale, and the units it writes carry the scale as the old ones did: no leg is rounded to fold
it in, so a kept leg's units stay exact and nothing is stranded (XS-2; folding it in would leave up to
`supply / 1e18` raw units of each leg owned by no share at every fill). The scale therefore only shrinks; an accrual
that would shrink
it to zero, which only a second lifetime's gap could ask, is not charged. Its integer floor leaves at most `supply ·
units / 1e36` raw units of a leg per accrual, a part in 1e18. Every accrual restarts the clock, so a dust supply cannot
carry idle time over to the next minter (XS-1). The settlement arithmetic itself lives in
`WeightedMath`, a stateless contract deployed before the factory, which the hub reaches by STATICCALL
through its `MATH` immutable, because the scale pushed the hub past EIP-170; the hub still reads every balance, and the
math holds nothing and reads nothing. No price enters either.

## 5. Flows

`docs/integration.md` walks through each flow for an app. In short:

- **Create.** A wallet the owner approved picks 2 to 200 listed coins and their percentages; the app derives the units
  at its own prices and shows the address and the index's wrapped share of value, and the wallet creates, with its
  first issue in the same call up to about 125 components (`createAndIssue`), or with `createIndex` and an issue
  afterwards. A partner
  asks the team, which creates the index and hands on its creator role, fee included (`transferCreator`,
  `acceptCreator`).
- **Mint and burn** through the zap (up to about 35 components, on coins with a route), through the basket builder
  over several transactions (any size, on coins with a route, the rest deposited in kind), in kind (up to 200), or at
  a limit through `MintRequests`, filled by anyone who holds or can issue the shares.
- **Rebalance.** The owner or guardian starts, with a quote (section 3.9): the first time once the index's interval,
  7 to 91 days, has passed since its creation, and then a week or more after each fill; 2 hours of notice; then a
  4-hour auction in which an executor names the units from its own prices, previews the fill with
  `previewRebalance(newUnits)`, and settles once its gain clears the bar and it holds the quote, preferably through
  the bounded overload. The bot in `keeper/` is one such executor and holds no role; anyone may run one. Its bidding,
  and any other honest executor's, is what makes the price fair (section 3.5). It starts nothing, and prices its own
  trades off chain, from Pyth's prices served by Hermes, which needs an API key; its fills post no price.
- **Restock.** A coin no Ethereum pool sells, most Wormhole copies among them, reaches an executor's fill only from its
  stock. Beside the keeper runs its restock service (`keeper/restock.mjs`), under a key of its own,
  the treasury, which the executor's owner pins: it buys such a copy on its home chain's DEX, bridges it into the
  executor through Wormhole's Token Bridge (`redeemBridged`), and bridges spare stock back out (`bridgeOut`), only to
  the home-chain wallets the executor's owner pins, to sell there; USDC for the buys moves by CCTP. What arrives earns
  the keeper stock allowance only within the restock allowance the executor's owner sets per coin, so restocking never
  raises what a stolen keeper key can deliver (RS-1), and the treasury holds at most the owner's figure of USDC off the
  float (RS-2). It serves EVM home chains alone (`audits/retired/non-evm-restock.md`), and of the copies on
  Ethereum's list it serves AVAX by default (`keeper/README.md`, `audits/internal/restock-review-rs.md`). None of it
  is a protocol contract or role: the hub sees an executor that delivers.
- **Leaving.** Issue and redeem stay open through notice and auction. Once the auction is live an executor can order
  its fill ahead of a public exit, and shares issued while a rebalance is pending share its haircut (RT-02).
- **Frozen component.** `redeemSkipping` and `claim` for holders, the keep mask for rebalances.
- **Valuation** is off chain: `value per share = Σ units_i × price_i` from the app's own prices.

## 6. Key design decisions and rationale

**In-kind core, swap layer on top.** Splitting custody (the hub) from convenience (the zap) keeps the part that holds
funds small and admin-free, and lets the swap layer be replaced without touching any index.

**A price can only refuse.** A price that accepts a fill makes whoever signs it a party over the funds: a settlement
read from feeds halts on a stale one and only approximates a bound at market prices (CR-L06), and when v5's
settlement read Pyth, three of Pyth's five signing keys could take up to a fifth of each component per fill. So the
executor names the units and the index checks a gain in units (section 3): the settlement's safety rests on no feed
and no price signer, and nobody's keys stand between the holders and their coins, since no contract reads a price.
On units alone a fair price needs an executor bidding, and a lone executor keeps the index's whole distance from its
weights (section 3.5). So every start posts the owner's or guardian's quote, and a fill the units accept must also
hold it within its tolerance (section 3.9): a governance input no contract fetches, which can only refuse a fill the
bar accepts. In the retired Pyth-checked build Pyth's prices played that part (section 3.10); its feeds cover only part
of the lists and serve stocks in US hours only. The price is never the reason a fill is accepted, so a price that is
wrong leaves the units' bound and takes nothing more. In `src/` and `abi/`, `test_A713_noContractReadsAPrice` fails
if any file names a Chainlink feed, a pool's price or any other common price source (A7-13), and
`test_noContractNamesPyth` if any names Pyth. Do not let a price accept a fill, size an amount, or reach an issue, a
redeem or a claim.

**Fixed constituents, weights behind a notice.** Nobody, the creator included, changes an index's coins; a new list
means a new index. The weights change only when the creator proposes new ones and 7 days of notice pass (section 2),
and the units follow at the next rebalance. An index holds its own units and weights from creation, so no relisting
or delisting reaches it, and its address commits to every component's token, units and weight and to its config, so a
front-runner's copy lands at its own address (LR-05).

**An index is created by an approved wallet, and creating it can buy it.** On units alone an index created off its
weights carries that distance from its first day and loses it to whoever fills its auctions: on the exact model, one
last-second fill takes 15.5% of a 50/50 index created 90/10 by value, and at the worst a fifth of an index per fill.
No contract can compare units with weights without a price, so `createIndex` and `createAndIssue` revert
`CreatorNotApproved` for any wallet the factory's owner has not approved (`setApprovedCreator`), the team creates on
the weights at the app's prices, and every fill is held to the roles' quote, which bounds what a lone executor keeps
to its tolerance (section 3.9). In the retired Pyth-checked build a creation was also held within 5% of its weights at
Pyth's prices (`OffWeights`, section 3.10). `createAndIssue` issues the index's first shares in its initializer, the
ordinary issue with the creator as payer, so creating an index is buying it and no index is left that its creator
could not back; it does not keep an index from being emptied later, since every holder can redeem. The approval is read at
creation and nowhere else: it gates no issue, redeem, rebalance or handoff of the creator role, it reaches no index that
exists, and it gives no power over funds.

**On Ethereum, the missing coins wrapped.** About 71 of the top-300 candidates exist on Ethereum through their
issuer; held on BNB Chain instead, the same universe would have wrapped 71 legs. Wormhole is the one bridge accepted for
wrapping: anyone attests a coin on its home chain and the bridge deploys the copy on Ethereum. The cost is a new trusted
party over every wrapped leg (section 7). Two Wormhole copies are listed (`script/Listings.sol`): SOL's, which a
Uniswap pool trades, and AVAX's, which the restock serves from its EVM home chain. A copy no Ethereum pool trades can
reach a rebalance only from stock bridged in, so a copy whose restock does not run is not listed: the copies of JUP,
PYTH, SUI, APT and ALGO, homed off the EVM, are off the list (`docs/design/bridged-coins.md`), and so are OP's, which
the restock found no route to buy on Optimism, and AERO's, a copy of Aerodrome's AERO, which Aero replaced. The coins
BNB Chain's deployment holds in kind (XRP, ADA, LTC, DOT, ATOM and BNB) are held there and not as copies. DOGE's copy
is off the list too, since a price of DOGE does not price the copy; so are BTT's and SEI's, their bridges closed or
closing (RX-28, RX-32), and SAND and RLB after the source reading. ZK is tiered Bridged, ZKsync's bridge copy of a token
issued on ZKsync Era (RX-19). Tether Gold and the 353 Ondo stocks and ETFs do not count toward the hundred, so 60
coins of the top 300 are listed; 26 more copies await an attestation through Wormhole's SDK, each of which, without
an Ethereum pool, would meet the same bar, the restock serving EVM home chains alone
(`audits/retired/non-evm-restock.md`), and FIL's waits for a reading of its Binance-Peg source
(`docs/design/wormhole-legs.md`, section 2a, and `docs/design/pre-mainnet-readings.md`, section 3).

**Up to 200 components**, as many as the contracts carry.
Every path of the hub and the factory fits EIP-7825's per-transaction cap of 2^24 gas, 16.78M, at 200, measured on mock
tokens with every account cold (`test_theMostComponentsFitOneTransaction`, which lets no path pass five sixths of the
cap):

| Operation | Gas at 100 components | at 200 |
|---|---|---|
| `createIndex` | about 5.3M | about 13.3M |
| `issue` | about 4.5M | about 8.9M |
| `startRebalance` with a quote, which stores a price per component | about 1.4M | about 2.7M |
| `executeRebalance` under that quote, an executor that already holds the bought tokens | about 4.4M | about 8.8M |
| `redeem` | about 3.7M | about 7.5M |
| `redeemSkipping`, every component skipped | about 5.1M | about 10.2M |
| `claim` | about 53k | about 53k |

Creation bounds the count: it compares every pair of components, so its gas grows with the square of the count
(18.5M at 250, 56M at 500), and it passes the cap near 234. The limit is 200 and not 234 so that a path stays open
on an index that already exists when a token transfers dearer than a mock or gas is repriced. Under EIP-8037, which
Sepolia runs, a new storage slot costs 97,920 of state gas: `redeemSkipping` of 100
with every component skipped, which writes two slots a component, needed a limit of 23.1M there (measured at commit
`20ed37a`, not merged), so about 46M at 200, three quarters of Ethereum's block of 60M. A keep mask is one word, so no
build of these contracts holds more than 256. More than that, 500
or 1,000, needs creation, issue, redeem and the fill each spread over several transactions: another design.

Real tokens transfer dearer than mocks. On a fork of Ethereum at block 26,464,080, with 200 of the 414 listed coins
in one index (the first 200 a test can fund, Ondo's stocks and ETFs among them), `issue` in kind cost 14.7M, a fill
14.2M and `redeem` 9.6M, every account cold
(`testFork_everyCoinIssuesRebalancesAndRedeems`, which requires both to fit a transaction). An index's creator
simulates its own `issue` first: one too wide to issue with its real tokens can be created and never minted.

A fill that swaps inside the call costs an estimated 150k a leg on top (v4's hybrid design, section 9.1), so swaps
inside a 100-leg fill do not fit, still less a 200-leg one, and a fill that wide needs an executor with inventory, or
names new units for some of the legs and leaves the rest at theirs. The zap stops near 35
components (section 2).

## 7. Security model

- **Trust.**
  - The factory owner (a Safe), who lists tokens and approves which wallets may create an index, at once, proposes
    guardian changes behind a public delay, and hands over ownership in two steps with no delay; the guardian, who can
    cancel rebalances, delist, start a rebalance, with a keep mask or without, posting its quote, pause the
    minting of new shares, which only the owner resumes, and cancel its own removal but not its replacement. The
    owner starts and cancels rebalances too. The guardian is the guardian's Safe itself.
  - The owner and the guardian, for rebalancing: only they start one, and every start posts their quote, the one
    price a contract takes. It can only refuse a fill: a wrong, stale or hostile quote stops its own proposal, which
    a cancel already can, and gives a compromised role nothing over funds; what it adds to a cancel is that its poster
    can settle a sliver under it, which holds the index for `MIN_REBALANCE_INTERVAL`, a week (RW-3). A quote that is
    right caps what a lone executor keeps at its tolerance of what it trades, counted at the quote's prices, which
    are fixed at the start, so the tolerance plus the market's move since (section 3.9, CA-M5); a wrong one leaves a
    fill the units' bound: the index's distance from its weights, 0.3 to 0.6% of an index in an ordinary week, 5.0%
    after one coin of two doubled (section 3.7). If the roles start nothing, the index does not rebalance; no funds
    are at risk, and holders mint and exit throughout. No price feed, signing key or oracle's governance is a party:
    no contract reads one.
  - Wormhole's guardians, for the wrapped legs: a quorum (13 of 19) can forge a bridge message, minting unbacked copies
    or upgrading every wrapped token's code at once, with no timelock. For the chains on delegated
    guardian sets (BNB Chain, Kaia, NEAR, Sui, Arbitrum, Monad), five of seven named guardians suffice to mint, so most
    listed copies rest on five keys (RX-6). The chain a copy comes from is a party too: a copy whose home side closes
    its bridge redeems for nothing (RX-28, RX-32). Their reach is the whole of every wrapped leg, and through a fill
    the bounded share of the rest that a worthless coin can draw (section 3.7), so the app shows every index's wrapped
    share of value. Redeem always pays the copies out; turning them into the coin needs Wormhole live.
  - The whitelisted tokens and their issuers, each labelled in the app: BitGo for WBTC, Tether for Tether Gold, Ondo
    for every stock token, and both Binance and Wormhole for a copy wrapped from a Binance-Peg coin.
  - For the zap only: Uniswap's Universal Router and the V4 PoolManager.

  Executors are untrusted. Users trust no one with custody.
- **What can move a basket's shape or value.** Only a fill: units move to what its executor names, each component
  keeping at least `1 − MAX_TURNOVER` of its units and at most `1 + MAX_GROWTH` of them (V5-M2, RX-15), the weighted
  product of the units never falling, at most once every `MIN_REBALANCE_INTERVAL`. On its weights an index loses
  nothing to a fill; off them a lone executor keeps at most the distance from the weights (section 3.7), and under
  the quote at most its tolerance of what it trades at the quote's prices, plus the market's move since the start
  (section 3.9, CA-M5). Constituents are
  fixed at creation; a change of weights waits out a notice of 7 days and moves no coin itself. Rounding goes the holders' way everywhere.
- **The guardian's stalls.** `cancelRebalance` has no window and no rate limit, so a hostile or compromised guardian can
  cancel every auction at its last second until the owner replaces it, after `GUARDIAN_DELAY`, which the guardian cannot
  cancel: a trust assumption of the role (DA-12). A quote no fill can hold stalls its own proposal in the same way.
  A rebalance that leaves a pair of small components moving, behind a keep mask or under a quote that refuses every
  trade worth making, can also be filled with a gift to that sliver, and every fill restarts `MIN_REBALANCE_INTERVAL`
  alone (XS-3, RW-3), so the stall can outlast the replacement by up to a week, and by an auction the outgoing
  guardian left pending, `REBALANCE_DELAY` + `AUCTION_DURATION` more (RX-44). While a replacement is pending the owner
  cancels the outgoing guardian's keep-mask proposals, within the 2 hours of `REBALANCE_DELAY`, and monitors watch
  `RebalanceStarted` with a non-zero `keepMask` (RT-07). Neither stall moves funds; holders redeem throughout.
- **Reentrancy.** `nonReentrant` on the hub's thirteen entry points that mint, burn, pay, accrue or rebalance
  (`test_R11_everyEntryPointIsGuardedDuringTheCallback` re-enters every one of them), on its two that only the
  factory calls, `setWeights` and `initialize`, the second because it may issue the index's first shares
  (`test_theFirstIssueIsUnderTheGuard`), on
  `createIndex`, `createAndIssue` and `executeWeights`, on the zap's seven (CR-I26), on every entry point of `BasketBuilder` and on every entry point of
  `MintRequests`. The new units, the nonce and the cleared proposal are written before any rebalance transfer, and the
  callback goes only to `msg.sender`. Wake's reentrancy detector does not model the guard; its documented suppressions
  are the `redeem` call in `IndexZap._burnBasket`, the `permit` call in `IndexZap._tryPermit`, the `redeem` call in
  `BasketBuilder.redeem`, the clone's `initialize` call in `WeightedIndexFactory._initializeIndex`, and the executor
  callback in `WeightedHub`. RW-6 adds a sixth, a block around the `accrueFees` call in
  `WeightedIndexFactory.acceptCreator`: that function has no guard, and is safe because the callee is the factory's
  own clone, which calls no token and no account there.
  Inside `issue`, `redeem` and `executeRebalance`, supply, units and balances change at
  different moments, so integrators value an index from `components()` and independent prices, never from
  `balanceOf(index)` and `totalSupply()` (VR-05).
- **Clone safety.** The implementation has initializers disabled; `initialize` is `FACTORY`-only and runs in the same
  transaction as the clone; uninitialized instances cannot issue, redeem or rebalance; `isIndex` is the only trusted
  registry, and the zap and `MintRequests` check it.
- **Token behaviour.** `issue` verifies received amounts and that each can leave again (RW-8).
  A paused or blacklisting component does not freeze the rest of
  a basket: `redeemSkipping`, `claim` and the keep mask route around it. Policy: standard ERC-20s, 6 to 18 decimals, no
  fee-on-transfer, rebasing or callback tokens, a holder able to send itself one raw unit at no cost (RW-8), and no
  token whose ledger a second address also writes (RW-10). Stables are mint currencies, not components.
  The admission check is
  `script/CheckToken.s.sol`, whose default WBT rule refuses a token that can both blacklist a holder and destroy its
  balance; the owner admitted Tether Gold and Ondo's stocks over that rule.
- **Arithmetic.** Units below `2^96` (`SafeCast`), and at most `maxUnitsOf(token)`, never above `MAX_UNITS`, at
  creation. A leg's change `x` lies in `[−0.2, 1]` at 1e18 once the caps hold, so the score's numerator stays below
  7e73, inside `int256`, and two hundred weighted scores fit with room to spare. Every product of shares and units, and
  each cap, goes through 512-bit `mulDiv`. Units beyond `uint96` stop a fill rather than wrap (V5-L3, RX-61).
- **Operations.** `script/DeployWeighted.s.sol` deploys the factory (and through it the math and the hub's
  implementation), the zap, the basket builder and `MintRequests`. `OWNER` and `GUARDIAN`, the guardian's Safe, are
  required and must differ. On chains 1, 56 and 8453 the router and the stablecoins come from that chain's address
  book (`script/MainnetAddresses.sol`, `script/BnbChainAddresses.sol`, `script/BaseAddresses.sol`) and nothing else
  is accepted (`MainnetOverride`), and the script broadcasts only the build its release hashes record (CF-5). There the owner
  must be a contract that is not an EIP-7702 delegated account, and a Safe must need at
  least three signatures and have no enabled module; neither the guardian nor the broadcasting key may be one of its
  signers (SA-06). Neither role may be the router, the PoolManager, or any token or mint currency in the chain's
  address book (XA-39, CR-I37).
  Any other contract owner, such as a timelock, needs the operator's `OWNER_IS_NOT_A_SAFE`, set to its address (A7-08).
  After the listings the owner approves the wallets that create indexes (`setApprovedCreator`); nobody can create one
  before.
- **Known limitations** are listed in `docs/known-limitations.md`, linked from the README.

## 8. Verification

- **Unit and fuzz tests per contract:** `test/WeightedHub.t.sol`, `test/WeightedHub.fees.t.sol`,
  `test/WeightedHub.rebalance.t.sol` (exact settlements, the bar, the unit caps, the bound on and off the weights, keep
  masks, reentrancy, two hundred components), `test/WeightedHub.states.t.sol` (the rebalance state machine's transition
  matrix, section 3.1), `test/WeightedHub.quote.t.sol` (the quote of section 3.9: who may post one, what it must
  contain, the cap it puts on a lone executor, that it only refuses, that a wrong one stops its own proposal and nothing
  else, and that it ends with its proposal), `test/WeightedIndexFactory.weights.t.sol` (the changes of weights, the
  units following them under the roles' quote, and a creation with its first issue),
  `test/WeightedMath.vectors.t.sol` (455 settlements and 77 quote checks replayed against the exact-rational model of `test/vectors/settlement.py`, written from the spec;
  `test/vectors/proofs.py` checks the safety proof's chain in exact rationals with the standard library alone, section
  3.3; the method is that of `docs/design/settlement-vectors.md`), `test/WeightedMath.halmos.t.sol` (the integer
  properties stated for Halmos, which has not been run on it), `test/WeightedIndexFactory.t.sol`, `test/IndexZap.t.sol`,
  `test/WeightedZap.t.sol`, `test/BasketBuilder.t.sol`, `test/MintRequests.t.sol`, `test/Security.t.sol`, the scripts'
  suites, `test/Repo.t.sol` and the mocks' own tests in `test/mocks/Mocks.t.sol`. `MockWeightedExecutor` fills honestly,
  short, not at all, or reentrantly.
- **Invariant suites.** `test/WeightedHub.invariant.t.sol` runs random issue, redeem, `redeemSkipping`, claim, transfer,
  donate, moves of the test market's prices, time jumps, starts, cancels, and honest, bounded and short fills. It
  asserts that every component stays backed including open claims, supply and claims add up, the nonce counts fills, a
  short fill never settles, `canStartRebalance` is right, a fill settles exactly its preview, an accepted fill's gain is
  at least its bar and the bar is never zero (`gainBroken`), no fill sends out more than `MAX_TURNOVER` of a component's
  units (`turnoverBroken`) or more than doubles them (`growthBroken`), and the weights never change, since none of its actions proposes new ones.
  `test/MintRequests.invariant.t.sol` is described in section 2.
- **Security regression tests,** named after their ids, as `CLAUDE.md` gate 6 requires. v5's own that still bind:
  V5-M2, V5-L2 and V5-L3, re-targeted to the rule on units; V5-M1, V5-L1, V5R-1 and V5-I1 went with the Pyth-priced
  settlement, and V5-I4 with Pyth's return as a check (`audits/retired/pyth-check.md`), which went in turn
  with HK-15 and HK-25 (`audits/retired/quoted-rebalance.md`);
  V5-I2, V5-I3 and V5R-I2 are recorded by documentation, and V5R-I1 is retired with Stage B. The older ids that bind
  (R04, R08, R10, R11, R14 to R16, R21, DA-13, DA-14, DA-17, DA-22, SA-07, CR-I01, RT-01, RT-21 and others) are in the
  weighted suites, as `audits/retired/v4.md` and `audits/retired/oracle.md` list. The red team of the oracle-free
  mechanism's (RW-1, RW-2 and RW-6 to RW-10) are listed with their mutants in `audits/internal/red-team-rw.md`. The
  records under `audits/retired/` say which ids lost their test when a mechanism went: `audits/retired/v3.md`,
  `audits/retired/v4-stage-a.md`, `audits/retired/v4.md`,
  `audits/retired/stage-b.md`, `audits/retired/thorchain.md`,
  `audits/retired/pancakeswap-zap-venue.md`, `audits/retired/oracle.md`, `audits/retired/zap-ether.md`,
  `audits/retired/pyth-check.md`, `audits/retired/non-evm-restock.md` and `audits/retired/quoted-rebalance.md`. A
  retired id's test is
  never restored against the new design.
- **The mutation gate.** `test/mutants/mutants.json` holds the mutants as exact edits, the arithmetic's and the hub's
  among them (each rounding flipped, each cap dropped, the bar's rounding, start and half-life, the score's terms),
  and `test/mutants/run.py` requires each one's suite to fail.
- **Mainnet fork tests,** five Ethereum suites on real tokens and routers: the zap on V3 and V4 legs
  (`IndexZap.fork`); the address book, the code hashes of the router, the PoolManager and the V3 factory, the
  Wormhole copies against the bridge, and the lists on a fresh factory (`MainnetAddresses.fork`); the admission check
  on every listed token (`CheckToken.fork`); the WBTC pause exit, USDT's fee switch, stray router balances,
  `MintRequests` on the real stablecoins and the deploy script against real Safes (`Security.fork`); and the hub:
  every coin forge-std can fund issued, rebalanced and redeemed in one index, the liquid ones through the zap and a
  Uniswap-routed executor, and four drills, a WBTC pause, an executor that leaves a coin alone, a fill that reaches
  for more than a fifth of a leg and an auction nobody fills (`WeightedHub.fork`). BNB Chain and Base have suites of
  their own (`BnbChainAddresses.fork`, `BaseAddresses.fork`, `BaseStocks.fork`). [CHANGELOG.md](CHANGELOG.md)
  records each run.
- **Gates,** enforced in CI: the submodule check against `foundry.lock`, the check that no committed file names a path
  on its author's machine, `forge fmt --check`, `forge build --deny warnings`, `forge lint -D notes`, the ABI diff of
  the six committed ABIs, `forge test` (fork suites required on pushes to `main` and on pull requests into it from this
  repository), the keeper's executor and bot suites, 100% coverage on every file, the Wake detectors clean on `src/`,
  and the mutation gate, the workflow pinned whole by `test/Repo.t.sol` (A7-12). Aderyn reports nothing on `src/`
  (`aderyn.toml` gives each excluded rule its reason); CI does not run it yet.

## 9. Mainnet addresses

| Contract | Address |
|---|---|
| USDC | `0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48` |
| USDT | `0xdAC17F958D2ee523a2206206994597C13D831ec7` |
| WETH | `0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2` |
| WBTC | `0x2260FAC5E5542a773Aa44fBCfeDf7C193bc2C599` |
| LINK | `0x514910771AF9Ca656af840dff83E8264EcF986CA` |
| UNI | `0x1f9840a85d5aF5bf1D1762F925BDADdC4201F984` |
| SOL (Wormhole's copy) | `0xD31a59c85aE9D8edEFeC411D448f90841571b89c` |
| Uniswap Universal Router 2.0.0 | `0x66a9893cC07D91D95644AEDD05D03f95e1dBA8Af` |
| Uniswap V4 PoolManager | `0x000000000004444c5dc75cB358380D2e3dE08A90` |
| Uniswap V3 factory (`CheckToken`'s depth report) | `0x1F98431c8aD98523631AE4a59f267346ea31F984` |
| Uniswap QuoterV2 (fork tests) | `0x61fFE014bA17989E743c5F6cB21bF9697530B21e` |
| Wormhole token bridge (Portal) | `0x3ee18B2214AFF97000D974cf647E7C347E8fa585` |
| Pyth (where the keeper confirms its own prices; no protocol contract calls it) | `0x4305FB66699C3B2702D4d05CF36551390A4c69C6` |
| WeightedIndexFactory / WeightedHub implementation / WeightedMath / IndexZap / BasketBuilder / MintRequests | not deployed |

Every listed token, with the source of each Wormhole copy, is in `script/MainnetAddresses.sol`, and the list with each
token's tier in `script/Listings.sol`. The protocol's contracts call the tokens and the router and nothing else: the
V3 factory and the quoter serve scripts and tests, and no protocol contract calls Pyth, Ondo's oracle or the Wormhole
bridge. The keeper's executor, which holds no role, calls its Token Bridge to restock (section 5). `script/PythIds.sol`
holds each Ethereum coin's Pyth id for the keeper alone, and the keeper's catalogue (`keeper/bot/price-ids.mjs`)
holds the same ids, with BNB Chain's and Base's, for the prices it values its own trades at; no contract or
deployment script reads them.

## 10. Roadmap

**What remains before a mainnet**, in the order of `docs/design/wormhole-legs.md`, section 5, as
`docs/design/pre-mainnet-readings.md`, section 7, and the spec, section 9, update it: the 26 Wormhole copies still
to attest, through Wormhole's SDK, each served only if an Ethereum pool trades it, and FIL's source reading, each then through `CheckToken` and onto the lists, and RAY's `updateWrapped` from
Solana; a run of the fork suites on an archive RPC, which the red team's fixes (RW-1, RW-8 to RW-10) need too; a run
of the Halmos harness; the platform's fee policy and
the legal reading; the external audit, then `DeployWeighted`'s release hashes fixed at the audited commit (CF-5); the
owner Safe (3 of 5) and the guardian's Safe on each chain, then `DeployWeighted` and `ConfigureWeighted` over the
list, and the owner's approval of the wallets that create indexes; the roles' runbook and tool for signing a quote
with each start (`docs/deployment.md`); a Hermes plan that serves the keeper its own prices (no contract waits on
Hermes); the keeper's executor on the test networks, which run this build (`docs/deployment.md`); and the app side: `previewRebalance(newUnits)` and the listings as they now are, Wormhole Connect for bridging in and out, the
wrapped share and the Bridged and Custodial labels on every index, an index's coins shown against its weights, and a
filler for `MintRequests`.

**Backlog.** Mixed-venue legs that split one leg across V3 and V4, per-pair partial-fill auctions, a backstop for auctions too small to pay (the keeper fills only what
pays unless its operator sets a subsidy), an aggregator or Universal Router 2.1 zap, V4 pools on the Sepolia market,
and a second L2 deployment beside Base, if cheap minting for small buyers matters after launch.

## 11. History

The designs this one replaced, each with the record of what it retired; the versions, every step and every decision
are in [CHANGELOG.md](CHANGELOG.md).

- **v1 and v2:** the in-kind core and the zap, then on-chain rule rebalancing from Uniswap V3 pool averages.
- **v3:** prices from Chainlink USD feeds and execution through the Universal Router, tagged `v3.0.0`
  (`audits/retired/v3.md`). It never launches on a mainnet.
- **v4 Stage A:** a price-free market-cap index, units proportional to reference supplies the owner revised in
  batches, settled by a price-free auction on a band λ (`audits/retired/v4-stage-a.md`, `audits/retired/v4.md`).
- **v4 Stage B:** ownerless vaults on other chains driven by zkVM proofs of Ethereum's finality, with each chain's
  state verifier on Ethereum; built in large part, deployed nowhere, and deleted (`audits/retired/stage-b.md`).
- **v5's Pyth-priced settlement:** the hub fixed the second its prices belonged to, an executor brought a signed
  update, the targets came from those prices, and the auction ran on a multiplier μ that fell from 1.02 to 0.98; three
  of Pyth's five signing keys could take up to a fifth of each component per fill. The rule on units of section 3
  replaced it, and Pyth returned only as the check of section 3.10 (`audits/retired/oracle.md`,
  `audits/retired/pyth-check.md`).
- **Pyth's check and a creation on its weights:** every fill was also valued at Pyth's
  prices, and a creation held within 5% of its weights at them. The quote every start posts replaced both
  (`audits/retired/quoted-rebalance.md`).
- **Swap venues:** THORChain and the zap's first PancakeSwap legs (`audits/retired/thorchain.md`,
  `audits/retired/pancakeswap-zap-venue.md`), and the zap's ether entry points (`audits/retired/zap-ether.md`).

The v4 demo, the reviews' PoC tests and the records of retired designs are recoverable from git at `f83dcab`.
