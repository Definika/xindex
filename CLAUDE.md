# CLAUDE.md

Guidance for coding agents and humans working in this repository. This file is the only copy: it imports no other, and
Claude Code reads it as the project's instructions.

## What this is

Xindex smart contracts: a Foundry project where wallets the owner approves create crypto index tokens (ERC-20)
backed in kind (the Xindex team's), and
users mint them with USDC/USDT, and burn them back into USDC/USDT (or in kind)
through Uniswap's Universal Router, which reaches both V3 and V4 pools; the two stablecoins are the only currencies
since 2026-11-18 (the owner's call: "lets leave payments with only stable coins usdt and usdc"). Creators choose each coin's percentage, fixed
at creation with the coin list, and the index rebalances back toward those percentages through a permissionless
auction. **No contract reads a price** (since 2026-11-10, the owner's call, `design/2026-11-10-oracle-free-rebalance.md`):
the executor names the units a rebalance settles at, and the index accepts them only if a weighted gain in units
clears a bar that falls with time. Pyth, which priced the rebalance until then, is gone from the protocol. The web app
lives in a separate repo.

**Two deployments since 2026-11-13: Ethereum, and BNB Chain** (the owner's call that day: "lets also create bnb chain
factory or whatever is neccesery so on both sides we will have in kind tokens",
`design/2026-11-13-bnb-chain-deployment.md`). They share nothing: the same contracts, each under its own owner Safe
and guardian's Safe, each holding its own chain's tokens in kind. An index lives on one chain, and none spans both. The
BNB Chain side is built as scripts and tests, with no contract changed: `script/BnbChainAddresses.sol` (twelve coins,
nine of them Binance-Peg, labelled Custodial, and 104 wrapped xStocks since 2026-11-21), `V5_WHITELIST=bnb`, `CHECK=bnb` and
`test/fork/BnbChainAddresses.fork.t.sol`. The call reverses the owner's refusal of 2026-11-10 ("I want to stay on
Ethereum") and, in part, the one-index decision below, which still describes the Ethereum deployment as it stands. On
the same day the owner named which Wormhole copies leave Ethereum's list: the six wrapped from BNB Chain (XRP, ADA,
LTC, DOT, ATOM and BNB), since BNB Chain's deployment holds those coins in kind; the nine from other chains stay.

**A third deployment, on Base, since 2026-11-21** (the owner's call that day: "we have to add base",
`design/2026-11-21-base-deployment.md`), built as scripts and tests like BNB Chain's, with no contract changed:
`script/BaseAddresses.sol` (thirty-two tokens since 2026-11-22: WETH and AERO, issued there, ZRO, thirteen copies
Base's own bridge mints of coins on Ethereum's list, each proven on chain and labelled Bridged, and, the owner's call
of 2026-11-22, the six Coinbase Wrapped coins and Coinbase's ten stock tokens, Custodial,
`design/2026-11-22-coinbase-on-base.md`), `V5_WHITELIST=base`, `CHECK=base`, `test/fork/BaseAddresses.fork.t.sol`
and `test/fork/BaseStocks.fork.t.sol`. Coinbase's stocks are precompiles of Base that the pinned Foundry cannot
execute, so their suite runs an index of them on Base's own node (`eth_simulateV1`). Backed has no xStock there.
The three deployments share nothing, and only wallets the owner approves create an index on any of them.

**The Ethereum deployment: one index holds up to 200 coins (100 until 2026-11-21), of the top 300** (the owner's decision
of 2026-10-10, `design/2026-10-10-one-index-wormhole-legs.md`). `WeightedIndexFactory`, `WeightedHub`, `IndexZap` and
`MintRequests` hold Ethereum ERC-20s in kind: the issuer's own contract where Ethereum has one (71 candidates of the
top 300 today), and otherwise a copy wrapped by Wormhole's token bridge from the chain that has it (17 from BNB Chain,
nine of them Binance-Peg; 31 from Solana, Sui, Aptos, Base and the other chains Wormhole serves), labelled Bridged,
Custodial as well when the source is Binance-Peg. The list stands at 171
(`script/Listings.sol`): 109 of them Backed's wrapped xStocks, US stocks and ETFs, since 2026-11-21 (the owner's call:
xStocks in place of Ondo's 17 stocks, `design/2026-11-21-xstocks.md`), and of the 62 coins three Wormhole copies
(SOL, AVAX and AERO) since OP's copy left on 2026-11-21 (the owner's call, "remove op for now": the restock found no
route to buy OP on Optimism that day), the copies of JUP, PYTH, SUI, APT
and ALGO left on 2026-11-18 (the owner's call: no Ethereum pool trades them, and the restock that would bridge their
stock in from Solana, Sui, Aptos or Algorand has never run, `design/2026-11-18-bridged-coins-in-a-rebalance.md`), and
the six wrapped from BNB Chain on 2026-11-13 (the owner's call: BNB Chain's deployment holds those coins in kind, so no
listed copy has a Binance-Peg source any more), with 26 more copies to attest and FIL's held; DOGE's copy left it on
2026-10-14 (the owner's call, below); on 2026-10-18 the copies of BNB, SUI and SEI, which the count of 2026-10-10
missed, joined it, and SAND and RLB left it after the source reading (the owner's call); on 2026-10-19 BTT and SEI's
copy left it, their bridges closed or closing, and ZK moved to Bridged (the owner's calls on the red team's RX-28,
RX-32 and RX-19). The wrapping adds Wormhole's
guardians as a party whose reach is the whole of each wrapped leg, and the app shows every index's wrapped share of
value. Pyth's five keys, three of which signed any price (`design/2026-10-18-pre-mainnet-readings.md`), are no party
since 2026-11-10: nothing reads them. Nothing crosses a chain inside a protocol
contract: the app and the fillers bridge. The keeper's own executor, which is a filler's and holds no role, calls
Wormhole's Token Bridge to restock (2026-10-19). The BNB Chain deployment of 2026-10-07, shelved on 2026-10-10, was deleted on
2026-10-13 with its address book, list and fork suite, and built again on 2026-11-13 (above). No vault, no proof, no
bridge of our own, no speed limit and no freezer exist any more: Stage B (six vaults, eight state verifiers, the P1
and P2 proofs of Ethereum's finality, the hybrid index) is tagged `stage-b-2026-10-07` and deleted, and
`audit/2026-10-07-stage-b-retirement.md` records what went with it. Earlier: v3 (Chainlink prices, tagged `v3.0.0`),
v4's market-cap index (reference supplies and a price-free λ auction, deleted on 2026-10-06,
`audit/2026-10-06-v4-retirement.md`). Nothing is deployed on a mainnet yet.

Where it stands (2026-11-21). The bullets below are a history: those written before 2026-11-10 describe the
Pyth-priced rebalance as it then was, the bullet of that day says what replaced it, and the ones after it what was
built on it and found in it.
- The weighted index is built and reviewed twice (`audit/2026-10-05-v5-review.md`, `audit/2026-10-07-v5-logic-review.md`).
- The Ethereum deployment's scripts are built: `DeployWeighted`, `ConfigureWeighted` over `PythIds`, `CheckToken`.
- The hundred-coin list is built as far as Ethereum holds it: 93 listed on 2026-10-10 (the 49 of before, 31 more
  Ethereum-issued coins and 13 Wormhole copies that already existed, every one through `CheckToken` on a fork), and
  93 since DOGE's copy left on 2026-10-14, and on 2026-10-18 the copies of BNB, SUI and SEI, found already attested,
  joined and SAND and RLB left; on 2026-10-19 BTT and SEI's copy left, 91 in all, 73 of them coins that count toward
  the hundred; on 2026-11-13 the six copies wrapped from BNB Chain left, 85 in all; on 2026-11-18 the copies of JUP,
  PYTH, SUI, APT and ALGO left, 80 in all, 62 of them coins that count toward the hundred. 26 copies await an attestation on Wormhole's Portal (the queue of 31 less USX and CASH, stablecoins,
  BP, an exchange's token, S, which Wormhole does not serve, and FIL, held until its Binance-Peg source passes a
  source reading: RX-11, RX-20, RX-35, RX-64), a
  transaction on each home chain the owner sends (section 2a of the 2026-10-10 record lists them with the procedure,
  section 3 of `design/2026-10-18-pre-mainnet-readings.md` what is left); each then goes through the check and the
  lists. A hundred-coin index is minted in kind or through `MintRequests`, since the zap
  stops near 35 legs. On a fork of 2026-10-11, the 92 coins forge-std can fund issue, rebalance with real transfers
  and redeem in one index, and 45 of them trade through the zap within 2% on $1,000; SNX is out of that test only
  because its balances live in its `TokenState`, beyond forge-std's `deal`. That test's 14.9M gas for the fill counts
  its executor's own `deal` calls; on an anvil fork of 2026-10-12, with Pyth's real contract verifying an update signed
  by keys the test installed in Pyth's receiver, a fill of 93 legs cost 7.26M, Pyth's parse 2.34M of it.
- The engine the website needs was built on 2026-10-14 from the clean-sheet research record
  (`design/2026-10-14-mainnet-engine-research.md`): fees in shares (creator, platform, referrer), a rebalance interval
  per index, gated and unlisted indexes, a creator role in the factory, and `createIndex(..., params)`; the platform's
  policy is zero until the owner sets one. On 2026-10-16 the streaming fee was built as a unit scale, with the
  settlement arithmetic moved to `WeightedMath` for the hub's size (23.8 KB of 24.6 at 100 optimizer runs, down from
  1000 on 2026-10-14 and 200 after). The basket builder was built the same day (`src/BasketBuilder.sol`): a basket
  beyond the zap's 35 legs is bought over several transactions into an escrow of the minter's own, then issued in
  one, and sold the same way; it shares the zap's swap engine, `UniversalRouterSwaps`. On 2026-10-18 the owner took
  items 4 to 10 of the record's section 9 as proposed, with a creation fee of zero; the platform's fee, the referrer's
  share and the platform's streaming rate (items 1 to 3) are still open, so the policy stays at zero, and the legal
  reading (item 11) is counsel's.
- The keeper bot is built (`keeper/`, the keeper's own Foundry project and Node bot, with unit and end-to-end tests):
  it starts and fills auctions, fills `MintRequests` requests at their limits (the record's step 2, built 2026-10-16:
  `fillMint` and `fillRedeem` on the executor, which buys or sells the basket in the fill's own transaction, so a
  request wider than one transaction's swaps waits for stock), serves coins without a Uniswap route from its
  executor's stock, and holds no role. Its end-to-end test passed on 2026-10-17 (20/0, Tenderly's public archive)
  after the fixes of the audit of 2026-10-16, again on 2026-11-01 (20/0) after the red teams' fixes, with the
  restock's (94/0), and on 2026-11-02 (23/0, on an archive RPC) with the guardian relay's start the keeper sends
  (RZ-26). Since 2026-10-19 (the owner's call: "we need everything automated") a
  restock service (`keeper/restock.mjs`) keeps that stock filled for the Wormhole copies: it buys a coin on its home
  chain's DEX, bridges it in through Wormhole's Token Bridge into the executor, whose `redeemBridged` adds what arrived
  to the coin's stock allowance within the restock allowance the owner sets per coin, so restocking never raises what
  a stolen keeper key can deliver beyond the owner's figures (RS-1), and bridges spare stock back out, only to
  home-chain wallets the executor's owner pins, to sell there; USDC moves by CCTP, the treasury holding at most the
  owner's figure off the float (RS-2). It runs under a key of its own, the treasury, which the owner pins. Built for
  the eight EVM-homed coins with a market (XRP, ADA, LTC, DOT and, since 2026-11-01, BNB on BNB Chain; AVAX, OP,
  AERO); ATOM has none on BNB Chain, and JUP, PYTH, SUI, APT and ALGO wait for their chains' adapters. Since
  2026-11-13 it serves AVAX, OP and AERO by default: the five BNB Chain coins' copies left Ethereum's list that day.
- The security audit of 2026-10-13 (`audit/2026-10-13-security-audit.md`, Cloudflare's security-audit skill, ids
  `CF-1`..`CF-8`) found no exploitable path in the four contracts that hold index funds; its findings in the keeper,
  CheckToken, the deploy script and CI are fixed, CF-3 is a known limitation below, and CF-2 and CF-8 went with the
  THORChain planner on 2026-10-14 (`audit/2026-10-14-thorchain-retirement.md`).
- The security audit of 2026-10-16 (`audit/2026-10-16-security-audit.md`, ids `XS-1`..`XS-18`) reviewed the engine
  of 2026-10-14 to 16. Its findings are fixed: the streaming fee's clock restarts on every accrual (XS-1), a settlement
  keeps the scale rather than folding it into floored units (XS-2), a keep-mask fill restarts only
  `MIN_REBALANCE_INTERVAL` for a start without a mask (XS-3), the builder checks its way out before crediting an escrow
  (XS-10), and the keeper's five medium findings and three low ones are fixed in `keeper/`.
- The readings of 2026-10-18 (`design/2026-10-18-pre-mainnet-readings.md`): OP-PIP-132 is read (three of Pyth's
  five keys sign any price and any upgrade of its contract, and Hermes is a paid data plan), Ondo's corporate-action
  mechanism is read (CF-3: a multiplier of shares, never a balance change), the five fork suites ran again (CF-4's
  SAND pin among them), and the tokens listed on 2026-10-10 had their source read
  (`design/2026-10-18-token-source-reading.md`, CF-4). The owner's calls on it: SAND and RLB delisted, H, PLUME, SNX,
  SYRUP, GALA and MANA kept, and the twelve Ondo legs priced at their share's feed kept under the procedure of CF-3.
- The red team of 2026-10-18 (`audit/2026-10-18-red-team.md`, ids `RX-1`..`RX-67`) found no path that takes funds
  from holders or escrows outside the documented bounds. Its findings were fixed on 2026-10-19, the owner's call to
  "fix every finding": in the hub a leg's growth per fill is capped (RX-15), a price far from its own moving average
  is refused (RX-27), a leg a fill buys must be able to leave (RX-12), and issue refuses a leg below its backing
  (RX-8); in the factory units are capped in whole tokens (RX-5) and the creator role is handed on in two steps
  (RX-22); in the keeper, request fills are verified, bounded and pinned (RX-1, RX-2, RX-4, RX-9, RX-10), and the rest
  are documented. RX-3, documented then, was fixed in the hub on 2026-10-26 after an outside reviewer raised it again
  (the owner's call): a start reads every moving feed, and the auction is 4 hours (`test_RX3_...`).
- The review of 2026-10-31 (`audit/2026-10-31-review.md`, ids `AU-1`..`AU-3`) found no high or medium finding. Its
  three are fixed: a gated index no longer pays a referrer its gate would refuse (AU-1), `previewRebalance` takes
  Pyth's feeds and refuses a price far from its average, as the fill does (AU-2, an ABI change the keeper bot follows),
  and the keeper's redeem fill reads balances after paying the stablecoin (AU-3). The hub is 98 bytes under EIP-170.
- The red teams of 2026-10-31 (`audit/2026-10-31-red-team.md`, ids `RY-1`..`RY-9`; `audit/2026-10-31-red-team-ii.md`,
  ids `RZ-1`..`RZ-33`) found no path that takes holders' funds. Fixed on 2026-11-01: the request filler had valued
  nothing since RX-9's fix, and the restock's RY-6 fix would have stopped it, because viem returns Pyth's parse
  unwrapped (RZ-1); the restock's halving never quoted (RZ-2); stock left the needs board the moment it landed (RZ-3);
  the keeper values only prices Pyth's contract confirms, previews included (RY-7); the zap refuses WETH and the
  call's own token as recipients (RY-1; its WETH half went with the ether entry points on 2026-11-18); BNB joined the restock (RZ-5). The owner's calls of 2026-11-02 on the four
  left open:
  - A start must land in one slot, which a Safe cannot time (RZ-26): the guardian is a `GuardianRelay` its Safe
    controls, which `DeployWeighted` deploys; the Safe authorizes a start and anyone, the keeper first, sends it.
  - A collapsed leg stops the fills far sooner than was documented (RZ-4): the stop stays.
  - Issue does not probe a frozen leg (RZ-25): the app checks before it offers a mint; the hub is unchanged. (The
    hub makes the probe itself since 2026-11-14, RW-8.)
  - A need reaches the restock only for a fill that could pay `MIN_PROFIT_USD` at its best price (RY-8).
  - RY-3's self-referral waits for the fee policy (found again as RW-4 on 2026-11-14, and still waiting).

  The fork suites ran on the zap's change in CI on 2026-11-02 (`f2f4c18`): the five suites' 45 tests, 0 skipped.
- The protocol documentation review of 2026-11-01 (`audit/2026-11-01-protocol-docs-review.md`, ids `PD-1`..`PD-14`)
  read every protocol Xindex uses in its own docs. The contracts that hold index funds follow them all; every finding
  is in the restock service. It found three ways a compromised aggregator answer could take more than the bounds, all
  in the non-EVM swaps of 2026-11-01, which had never run:
  - Jupiter's other routes (PD-1), and its on-chain minimum, which lives in instruction bytes nobody read (PD-2);
  - Cetus's API-chosen package with no floor of ours (PD-3).

  The fourteen were fixed on 2026-11-02, the owner's call:
  - Jupiter's swap is read by its own IDL, from the front.
  - Every token account of the wallet is held in the simulation.
  - Sui's floor is split on chain.
  - The expiry rules no longer drop a move on a node behind.
  - A transaction is in flight only once sent.
  - Stale Circle signatures and VAAs are renewed.
  - Burns allow Iris's standard fee, at most 10 bps.
  - Panora's splits and integrator fee are checked.
  - `node keeper/restock.mjs --attest <chain> <token>` replaces legacy Portal, closed on 2026-06-30, for the copies
    still to attest (PD-7).

  The mutation gate runs the keeper's node suites since.
- v5 was deployed on Sepolia on 2026-10-26 from `07aeae1`, the build before the RX-3 fix, under a 2-of-3 test Safe;
  its four listings were executed on 2026-10-28, and its zap alone was redeployed on 2026-11-03 from `70ffa6f`, with
  the ether and permit entry points (`docs/deployment.md`, with the addresses). Sepolia runs Glamsterdam
  (EIP-8037): `forge script` broadcasts there need `--gas-estimate-multiplier 900`. The website and its backend, in
  their own repositories, serve it.
- The repository is under the Business Source License 1.1 since 2026-10-28 (`LICENSE`; MIT from 2026-10-26 until
  then, the owner's call to deter commercial clones): non-production use is free, the Additional Use Grant covers
  running the keeper against our deployments and integrating with them, and the Change License is MIT on
  2030-10-28. Our own `src/interfaces` stay MIT. The files copied from Pyth, Wormhole and Uniswap keep
  their own licenses (`NOTICE`).
- The rebalance state machine is written down (`design/2026-10-29-rebalance-state-machine.md`, 2026-10-29, step 1
  of the logic-hardening plan): eight states, the matrix of every action from each, the clock's boundaries and six
  invariants, with `test/WeightedHub.states.t.sol` taking every cell and 17 mutants of the hub checked against it.
  The hub did not change. Step 3 followed the same day (`design/2026-10-29-settlement-vectors.md`): an exact-rational
  model of the settlement written from the spec (`test/vectors/settlement.py`, standard library only) generates
  375 vectors (`test/vectors/settlement.json`) that `test/WeightedMath.vectors.t.sol` replays against
  `WeightedMath.settlement` word for word, every outcome and every cap among them; the 19 mutants of the math all die, two of them only on legs priced at
  one quantum of value. The math
  did not change either. Step 2 the same day (`design/2026-10-29-settlement-proofs.md`): Halmos could not finish the
  narrowest case (two 64-bit units at fixed prices) in ten minutes, since it explores every branch of `Math.mulDiv`,
  so the properties are proven on the exact model in z3 instead (`test/vectors/proofs.py`), over every integer in
  the hub's bounds: for two legs the turnover cap, the growth cap (its exact slack a quadrillionth of the leg, held
  there by the minimum trade), the `μ` bound with no slack, and the rounding directions, each reduced to lemmas
  z3 closes in seconds; for three legs all of them but the `μ` bound's last step, the multiplication of a proven
  inequality by `μ · s`, which z3 did not close and the record leaves as a hand step. Certora was not run (paid).
  Step 4 followed on 2026-10-31: the mutation gate. `test/mutants/mutants.json` holds 54 mutants as exact edits (the
  state machine's 16, the math's 20, the hub's ten this file lists and eight of the later fixes', the keeper's
  AU-3 among them), `test/mutants/run.py` applies each and requires its suite to fail, and CI's `Mutation gate` job
  runs them all, in about two minutes here. Every one is killed.
- The zap took ether and permits from 2026-10-29 (the owner's call): `mintWithEth`, `burnToEth`,
  `burnToEthWithPermit` and `mintWithTokenPermit`, the backlog's ETH in and out and one-signature USDC mint, with `WETH`
  a construction argument the deploy script resolved. Sepolia's zap serves them since its redeploy alone on
  2026-11-03. The ether entry points were withdrawn on 2026-11-18 (below); the permits stay.
- Only wallets the owner approves create an index (the owner's calls of 2026-11-09 and 2026-11-10, under "Product
  decisions"): the factory's `setApprovedCreator` and `isApprovedCreator`, `CreatorNotApproved` from `createIndex`,
  and mutants F1 and F2. The gate was removed for some hours on 2026-11-10, on the owner's call to reopen creation,
  and restored the same day once it was clear what open creation costs without a price on chain (the design rule "An
  index created off its weights"). The website's create page, and a new Sepolia deployment, since a new factory is a
  whole new deployment, follow.
- **The oracle-free rebalance** was built on 2026-11-10 (the owner's call: "we have to cut off oracles somehow and
  keep rebalance safely"; `design/2026-11-10-oracle-free-rebalance.md` is the spec). What it is:
  - The executor names every component's new units (`executeRebalance(uint256[] newUnits, bytes data)`). The hub reads
    no price. `WeightedMath` checks each leg's unit caps and the weighted gain `Σ w · L(Δunits / units)` against the
    auction's bar, which falls from a half by half every twelve minutes for four hours.
  - `L` is a lower bound of the logarithm, so an accepted fill never lowers the weighted product of the units, a
    constant-weight pool's invariant. At any prices the index is then worth at least `e^(bar − D)` times what it was,
    `D` its distance from its weights there. On its weights nothing can be taken.
  - Gone: Pyth's contract and interfaces, every price id, the price window, the confidence and moving-average checks,
    `μ`, `MIN_TRADE`, every payable entry point of the hub, and `GuardianRelay` (the Safe holds the guardian role
    itself again, since a start carries no update). `audit/2026-11-10-oracle-retirement.md` retires V5-L1, V5-M1,
    V5R-1, DA-01, RB-3, RX-3, RX-18, RX-27, AU-2 and RZ-26 in full and names every re-targeted test.
  - The exact model was rewritten from the spec (426 vectors), the rebalance, state-machine, invariant and security
    suites with it, and the mutants (the arithmetic's 24, the hub's 13): every contract mutant is killed. The hub is
    19,861 bytes, 4,715 under EIP-170. At a hundred coins `createIndex` costs 5.3M gas and a fill 4.2M.
  - The keeper follows. Its executor: `fill(index, newUnits, routes, maxAmountsIn, maxSupply, minUsdcDelta, deadline)`,
    not payable, its suite at 67 passing (`keeper/test/KeeperExecutor.t.sol`). Its bot names the units of its own
    fills (`keeper/bot/units.mjs`: the hub's arithmetic ported word for word and replayed against the 426 vectors,
    and `nameUnits`, the units that clear the bar while leaving the index the least), sends plain starts, leaves alone
    every leg it cannot value, and prices its own trades off chain at Pyth's prices from Hermes, each confirmed by
    Pyth's contract, through a coin-to-id catalogue of its own (`keeper/bot/price-ids.mjs`). Mutants U1 to U4.
  - The fork suites ran in CI on 2026-11-10 (559 tests, none skipped, `a9802b6`, merged as `e93c6b3`), and the
    keeper's end-to-end test passed on a mainnet fork the same day (24 of 24): plain starts, fills on the bar, a late
    fill, stock, the guardian's keep mask.
  - A quote the owner or guardian may post with a start was added the same day (the design rule "A quote can only
    refuse", the spec's section 10): `startRebalance(keepMask, prices, tolerance)`, `rebalanceQuote()`,
    `RebalanceQuoted`, `BelowQuote`, `InvalidQuote`, `WeightedMath.quoteCheck`, 77 vectors in the model, the suite
    `test/WeightedHub.quote.t.sol`, mutants Q1 to Q7 and the keeper's U5. The hub is 21,315 bytes, 3,261 under
    EIP-170.
  - Not done: the app's move to this build (it is converted to `5bbaf3e`, on a branch); a red team of the
    mechanism by reviewers who did not design it (it ran on 2026-11-14, below); the Halmos harness; a new Sepolia
    deployment.
    `test/vectors/proofs.py` is rewritten for the new arithmetic: it checks the proof's chain in exact rationals
    (the derivative identity behind `L(x) ≤ ln(1 + x)`, the margin at the cap, every rounding, every second of the
    bar, the amounts), standard library only.
- **Batch fills** were built on 2026-11-11 (the owner's call, after asking why a $100 buyer pays for a swap per
  coin: "then build it"; `design/2026-11-11-batch-fills.md`). No protocol contract changed; the keeper's executor and
  bot did:
  - `KeeperExecutor.fillBatch` fills several requests on one index, in one stablecoin, in one call: the shares the
    redeem requests escrowed go to the mint requests, the executor's own stock of the index's shares covers what they
    do not, and one basket is bought or sold for the difference. A further request costs about 56k gas on the
    three-coin test index, where a fill of its own costs a basket. `fillMint` and `fillRedeem` are unchanged.
  - Shares a batch hands over beyond those it brings in spend `stockAllowance[index]`, which only the owner raises,
    so a stolen keeper key takes no more of the share stock than the owner's figure (CF-1's bound, mutants B1 and
    B2); the float's request allowance measures the batch as a whole, as a single fill's.
  - The bot plans batches before single fills (`batchGroups`, `planBatch`): a request need not pay `MIN_PROFIT_USD`
    alone, the batch must. `SHARE_STOCK_USD`, zero by default, is the share stock it aims to hold per index.
  - Tests: the executor's batch section (78 passing in the suite), `keeper/test/unit/batch.test.mjs`, and
    `keeper/test/harness/requests.test.mjs`, which drives the request filler against a fake chain and is not in CI
    because it imports viem; mutants B1 to B12, all killed.
  - Found on the way, in the bot since the quote (`6c871fb`): its start simulation wrote zero into the hub's
    `quoteProposal` slot, which on an index never started names the auction being simulated, so every first start
    failed with `Panic(50)` and the keeper would not have started a new index's first rebalance. It writes
    `NO_QUOTE_PROPOSAL` now (`test_theBotsNoQuoteValueBindsNoProposal`). Nothing on chain was wrong. With it the
    keeper's end-to-end test passed on a mainnet fork on 2026-11-11 (24 of 24); on `6c871fb` it fails at its first
    start.
  - Not done: the keeper's end-to-end test has no request scenario, so no batch has filled against real pools;
    gasless signed orders and a limit that improves over time (the record's steps 2 and 3); a bot policy that builds
    share stock ahead of demand.
- **The BNB Chain deployment** was built on 2026-11-13 (the owner's call; `design/2026-11-13-bnb-chain-deployment.md`).
  No contract under `src/` changed, and the release hashes did not move.
  - `script/BnbChainAddresses.sol` is BNB Chain's address book: twelve coins (WBNB, BTCB, ETH, XRP, ZEC, ADA, BCH, LTC,
    DOT, ATOM, ASTER, STABLE), the list of 2026-10-07 less SOL, DOGE, AVAX, FIL and TRX, each left out by a ruling
    already made; Binance-Peg USDT and USDC, 18 decimals each; and Uniswap's Universal Router 2.0.0 there, the same
    build as Ethereum's.
  - `DeployChecks` pins chain 56 as it pins chain 1; `ConfigureWeighted` lists `V5_WHITELIST=bnb`; `CheckToken` takes
    `CHECK=bnb` and reads depth against WBNB and USDT. The zap's wrapped coin there was WBNB, so its ether entry points
    took and paid BNB, until they went on 2026-11-18.
  - Found on the way: Ethereum's router address has code on BNB Chain, a byte-identical replay of Ethereum's
    deployment, and `isPinnedChain` read that as "this is Ethereum", so a deployment on BNB Chain resolved Ethereum's
    book and stopped at its WETH address. Nothing could have been deployed wrongly. The first fix that day told
    BNB Chain by its own router's code before the chain id; the safety check of the same day found that anyone can
    replay that router onto Ethereum (both routers are CREATE2 deployments from a public factory, and BNB Chain's
    already stands on Base), which would have stopped every deployment on Ethereum at WBNB's address. A pinned
    chain's own id decides now, and a router's code only under any other id (mutants N1, N2 and N5; the record's
    sections 3 and 8).
  - The fork suite passed on BNB Chain's state on 2026-11-13 (13 of 13, block 133,361,996): a deployment from the
    book, the twelve listed and through `CheckToken`, an index of all twelve issued, rebalanced with real transfers
    and redeemed in kind, `MintRequests` filled in USDT and USDC, and the zap minting and burning an index of WBNB,
    BTCB and ETH in USDT and in BNB on Uniswap's real pools (in BNB no longer since 2026-11-18: the suite shows a
    payment in WBNB refused instead).
  - What it costs, said to the owner: no index spans both chains; nine of the twelve are in Binance's custody; and
    Uniswap, the zap's one venue, has a market worth routing for six of the twelve (PancakeSwap holds the rest), so
    the other six mint in kind or through `MintRequests`.
  - Ethereum's list lost the six copies wrapped from BNB Chain the same day (85 coins, `script/Listings.sol`).
  - Not done: the owner Safe and the guardian's
    Safe on BNB Chain; the `BNB_RPC_URL` secret, without which CI skips the BNB Chain suite; the source reading of
    the twelve; the keeper's BNB Chain preset, executor and stock; the app.
- **The red team of 2026-11-14** (`audit/2026-11-14-red-team.md`, ids `RW-1`..`RW-10`) read `src/` alone: the red
  team of the oracle-free mechanism by reviewers who did not design it. It found no path that takes funds at rest
  from an index with real, dispersed supply, from a zap user, or from a builder escrow of an ordinary token, and one
  chain that took a requester's stablecoins on a dust index (RW-1 with RW-2). Six of the ten were already recorded
  here, which a reading of `src/` alone could not know; the record says which. Fixed the same day:
  - An index under one whole share does not rebalance (RW-1), which closes the free walk of a dust index, a known
    limitation since 2026-11-10. The holder of a whole supply of a share or more can still walk the units.
  - `MintRequests` fills a request only at the `rebalanceNonce` it was made at (RW-2), and a filler may bind its
    fill to the request it priced (`fill(id, amount, expected)`, `requestHash`, RW-7). `fill(id, amount)` stays and
    the keeper's executor is unchanged: a draft that removed it broke the keeper's build, seen only at the port.
  - `acceptCreator` accrues the streaming fee to the outgoing creator first (RW-6).
  - Issue probes that each leg it pulls can leave again (RW-8). RZ-25's call of 2026-11-02 had left that check to
    the app, so this one is the owner's to confirm. The hub is 21,341 bytes, 3,235 under EIP-170.
  - The engine tells a router's stray from a hop's unsold input, and the zap offers the stray where it forced it
    (RW-9); a swap measured against a balance two addresses write reverts `SharedBalance` (RW-10).
  - Recorded by documentation: a sliver fill, which a quote can make certain (RW-3), self-referral (RW-4, which is
    RY-3) and a holder's top-up through a fill (RW-5).
  - `getRequest` returns one more field and all four release hashes moved, so every decoder of a `Request` follows
    and a new deployment is a whole one. The vectors are 431; the suite has 555 tests, twenty-three of them named
    `test_RW..`; the mutants W1 to W29 are all killed.
  - Not done: the fork suites, Ethereum's five and BNB Chain's, for want of an RPC where it was built. Gate 4
    requires them for RW-1 (the hub's rebalancing), RW-8 (issue's probe, which has met no real token), RW-9 and
    RW-10 (the zap and the engine), and they are what runs `MintRequests` on the real stablecoins (RW-2, RW-7).
    Also not done: the app and the backend; a Sepolia deployment, without which the keeper of this build decodes
    no request there (`docs/deployment.md`).
- **USDC and USDT are the only currencies** since 2026-11-18 (the owner's call: "lets leave payments with only stable
  coins usdt and usdc", and, asked how strict, the lock on chain rather than in the app alone;
  `audit/2026-11-18-zap-ether-retirement.md`). On both chains:
  - `IndexZap` takes and pays its `USDC` and `USDT` alone: every entry point reverts `NotAStable(token)` on any
    other `tokenIn` or `tokenOut` before anything moves. `mintWithEth`, `burnToEth`, `burnToEthWithPermit`, the zap's
    `WETH`, its `receive()`, `NotWETH` and `ValueMismatch` are gone; no entry point is payable. The burn no longer
    pays out a component or any other token either.
  - `BasketBuilder.buy` and `sell` take the builder's `USDC` and `USDT` alone; `deposit` and `withdraw` still move
    any token in kind. Both constructors are `(factory, router, usdc, usdt)`, and `NotAStable` moved from
    `IMintRequests` to `IXindexErrors`.
  - `DeployWeighted` takes no `WETH`; it gives the zap, the builder and `MintRequests` the same two, and
    `checkDeployment` refuses a zap or builder whose pair is not `MintRequests'`. `DeployChecks.pinnedWeth` is gone,
    and `IWETH9` is back in `script/interfaces` for the Sepolia test market alone.
  - Mutants S1 to S7, all killed; the release hashes moved. The pass-through leg's tests (DA-15) run on an index
    holding USDC; tests whose currency was a token of their own build a zap or builder with it as its USDT.
  - Fork suites, on public RPCs pinned near the head on 2026-11-18: BNB Chain's 13 of 13 (`testFork_theZapRefusesBnb`
    among them), `Security.fork` 9 of 9, `MainnetAddresses.fork` 8 of 8 (its wide count, stale at 87 since `4e4751f`,
    is 81), `IndexZap.fork` 11 of 12 and `WeightedHub.fork`'s four drills. Left: `IndexZap.fork`'s
    `testFork_mintWithUSDC`, whose sanity floor of $100 the basket's $91 at the head misses (price, not code);
    `WeightedHub.fork`'s two whole-list tests, which the public node refused for archive state; `CheckToken.fork`. An
    archive run at the pinned block settles all four. Not done either: the app's ether paths (the app repository's
    site and API still offer ETH), which go with its move to this build.
- **Bridged coins in a rebalance** (2026-11-18, `design/2026-11-18-bridged-coins-in-a-rebalance.md`). Asked how an
  index rebalances a coin no Ethereum pool trades, the answer kept: the keeper's executor holds it as stock and the
  restock carries only the net through its home chain, since every index rebalances a coin the same way at once and
  nothing on Ethereum nets it. Built on it, in the keeper alone:
  - An auction's needs go on the restock's board before it opens: a proposal through its two-hour notice, which no
    check had read, so its entry lapsed after 15 minutes and the restock could send its stock home; and an index the
    keeper may start within `PRESTOCK_LEAD_SECONDS`, a day by default (`bestCase`, `prestock`, `M.startStage`,
    mutants K1 to K3). The keeper's end-to-end test checks the board at a start, through a notice and a day ahead,
    and passed 29 of 29 on a mainnet fork that day (block 26,441,062), with NVDAon priced under the Uniswap pool it
    has grown since, so that stock still serves it.
  - The stock's price is the operator's, accepted at launch sizes with no hedge (the owner's call).
  - The copies of JUP, PYTH, SUI, APT and ALGO left Ethereum's list (the owner's call, below): 80 coins. Their
    restock signers stay, unrun.
- **The audit of 2026-11-21** (`audit/2026-11-21-consolidated-audit.md`, ids `CA-H1`, `CA-H2`, `CA-M1`..`CA-M19`,
  `CA-L1`..`CA-L12`, `CA-R2-01`..`CA-R2-20` and `CA-S01`..`CA-S08`: the reports' own ids under a prefix, since v1
  already holds `M01`, `L06` and their neighbours). An agent's audit of `main` at `5b7635f`, in three passes and a
  follow-up, 61 numbered findings, handed over that day; not the external audit asked for below. It found no path
  that takes holders' funds from an index. The owner's call was to fix everything confirmed, the changes to `src/`
  among them. Thirty-three are fixed in code, seven by documentation, and twenty-one are left as they are, each
  with its reason in the record.
  - **`CA-H1`, the one real break of a stated bound.** `KeeperExecutor.fillBatch` spent the share stock's allowance
    on a count of the shares it was to bring in, and a redeem side paid nothing is never filled: with a stolen
    keeper key the whole share stock left with the allowance at zero. The count is now held against the shares the
    executor holds after the batch (`ShareStockShort`). Every fill also carries the hash of the request its keeper
    priced (`expected`, `RequestChanged`, `RequestsChanged`; CA-M6).
  - **In `src/`**, all four release hashes moved:
    - `MintRequests` and `BasketBuilder` keep `totalEscrow[token]` and take nothing into a token they hold less of
      than they owe (`Underbacked`, now in `IXindexErrors`; CA-H2, which is RX-8's rule on the two escrows).
    - `requestMint` and `requestRedeem` each have an overload naming the nonce the limit was set at (CA-M1).
    - The hub has `claim(token, to, amount)` (CA-S01) and `cancelRebalance(proposalId)` (CA-S02). It is 21,627
      bytes, 2,949 under EIP-170.
    - The builder refuses the paid token itself as a recipient (CA-R2-15) and a deposit that delivered nothing
      (CA-R2-16).
  - **The keeper's bot** names its units on the hub's own score, where it solved for the logarithm's optimum and took
    an eighth less in the tested case (CA-M7); dates the needs board by its last block that looked, not its last
    write (CA-R2-02); reports a request's need once (CA-M8); reads only the legs a fill moves (CA-R2-03); and leaves
    out one index whose tokens cannot be read instead of failing the round (CA-R2-04).
  - **The restock** runs again: on `main` it read `PYTH()` from the factory, which has had none since 2026-11-10. It
    also reads a transfer's completion back before settling it (CA-M10), locks its journal to one process (CA-M12),
    holds the day's budget to what the buys may cost (CA-M13), funds what the buys wait for before the float's
    target (CA-R2-10), sends no stock to a chain without gas (CA-R2-09) and leaves out a chain whose node is down
    (CA-R2-11).
  - **The invariant checker** no longer clears a breach it could not read (CA-M17), skips a range whose read failed
    (CA-M16), loses an alert the webhook refused (CA-M18) or trusts a head that stopped moving (CA-R2-14).
  - **The scripts**: on chains 1 and 56 the guardian must be a Safe of at least two signatures (CA-M4, the figure
    this record's reading and the owner's to change); `CheckToken` counts the admin role's holders and never prints
    an unread owner list as a count (CA-R2-17, CA-R2-18); CI's coverage gate fails a row cut short (CA-L11).
  - Mutants C1 to C43, all killed; B1 and B2 follow the rewritten line. The suite has 555 tests, the executor's 83,
    the bot's 232.
  - Fork suites, on public RPCs pinned near the head on 2026-11-21: `Security.fork` 9 of 9, `MainnetAddresses.fork`
    8 of 8, `WeightedHub.fork`'s four drills, BNB Chain's 13 of 13, the executor's 3 of 3, and `IndexZap.fork` 11 of
    12 (`testFork_mintWithUSDC` misses its $100 floor at the head's prices, as on 2026-11-18). Left for an archive
    run: `WeightedHub.fork`'s two whole-list tests and `CheckToken.fork`.
  - Not done: the keeper's end-to-end tests on this change; a new Sepolia deployment, the
    executor included; the app and the backend (the bound request calls, `cancelRebalance(proposalId)` in the Safe
    batches, `Underbacked` as a state to show); and before the non-EVM signers run, CA-M14, CA-L7, CA-R2-12 and
    CA-R2-13.
- **Backed's wrapped xStocks in place of Ondo's stocks** (2026-11-21, the owner's call: "use xstock 100 percent and
  delte ondo cause our team will contact them", `design/2026-11-21-xstocks.md`). No contract under `src/` changed:
  - An xStock's balance is its holder's shares times a multiplier, which a dividend raises and a fee or a reverse split
    lowers, so a bare xStock would strand dividends (CF-3) and fall below its backing on a cut (RX-8). Backed's
    ERC-4626 wrapper keeps balances fixed and carries the multiplier in `convertToAssets`: the list holds wrappers.
  - Read on chain that day: Backed's factories had deployed 1,560 xStocks and 118 wrappers on Ethereum, 113 of them on
    BNB Chain at the same address. Listed: every wrapper whose share has a Pyth feed that names it, the owner's rule for
    Ondo of 2026-11-19, 109 on Ethereum (172 coins) and 104 on BNB Chain (116). The 17 Ondo stocks left; their
    addresses and ids stay for a relisting, and the 352 of 2026-11-19 are committed unmerged on `feat/ondo-stocks`.
  - Who holds what: a 2-of-3 Safe upgrades every wrapper and xStock; one externally owned key mints xStocks, another
    burns only its own balance and sets any multiplier above zero, so it reprices every wrapped leg; that key owns 53
    of Ethereum's wrappers. Both layers pause (a 2-of-4 Safe) and refuse Chainalysis' sanctioned addresses. `CheckToken`
    finds every wrapper listable. No wrapper has a Uniswap pool.
  - The keeper values a wrapper at its feed times its rate, built the same day (the record's section 8):
    `convertToAssets` of one whole wrapper, read from the wrapper each round (`keeper/bot/rates.mjs`,
    `MAINNET_WRAPPED`, `M.atRate`), and read again 100 blocks earlier; a rate that moved more than 1% between the
    two, or was not read, values nothing, so that leg keeps its units and no request on its index is filled. The
    wait is the operator's twenty minutes, not a bound: the bot then takes the new rate. Read at block 26,464,080:
    95 of the 109 wrappers are empty, at a rate of one; wAAPLx 1.0024, wNVDAx 0.9918, wGOOGLx 78.9, and wMETAx
    1,001, an empty wrapper holding 1,000 raw units, since an empty wrapper's rate is anyone's to raise with dust.
    So the app and whoever names a new index's units must read the rate too. It fails closed by feed:
    `SHARE_PRICED_IDS` keeps every wrapper's feed, so a token at one that the bot reads no rate for, a wrapper
    added through `PRICE_IDS` without `WRAPPED_TOKENS`, stays a share-priced leg (RX-2; an independent review of
    the first draft found it valued at its feed). Mutants X1 to X16, all killed; the bot's unit suite has 247 tests.
  - Fork suites that day, on public RPCs near the head: BNB Chain's 17 of 17 at block 134,768,771, its new pin, among
    them every wrapper checked on chain and through `CheckToken`, and an index of WBNB and five wrappers issued and
    redeemed in kind on Backed's contracts (RW-8's probe included); Ethereum's `MainnetAddresses.fork` 9 of 9 and
    `CheckToken.fork` 9 of 9 at block 26,458,930, the wrappers checked in two halves (about twelve million gas each, so
    the whole list passes a test's 2^30); at block 26,459,085 `Security.fork` 9 of 9, `IndexZap.fork` 11 of 12 and
    `WeightedHub.fork`'s four drills. Left, as on 2026-11-18: `testFork_mintWithUSDC`, whose $100 sanity floor the
    basket's $83.75 misses (price, not code), and the hub's two whole-list tests, which the public node refused for
    archive state (HTTP 403) partway through discovery. An archive run settles all three.
  - Not done: the app, which must price a wrapper at its rate; the authorized-participant route with Backed (the
    owner's and counsel's), without which an operator adds the executor's stock of wrappers by hand; the keeper
    on BNB Chain.
- **The release candidate of 2026-11-21** (branch `release/2026-11-21-candidate`;
  `audit/2026-11-21-external-audit-package.md` is its brief for external auditors, and replaces the package of
  2026-11-02, which described the Pyth-priced build). The owner's ask that day: "I need complete Xindex with all
  problems solved", ready for the audit that comes before it holds funds. What the candidate is, and what ran on it:
  - The audit's fixes and the xStocks listing in one branch.
  - `MAX_COMPONENTS` is 200, where it was 100 (the owner's call that day, under "Product decisions"; the design
    rule "Two hundred is what the contracts carry"). It is the one change to `src/` since the audit branch, and it
    moves the factory's release hash alone. The whole-list fork test now holds all but one of Ethereum's listed
    coins in one index, 170 of 171 since OP left, and requires its issue and its redeem to fit a transaction: 10.4M
    and 6.9M.
  - The keeper's price of a wrapped xStock (above). An independent review of its first draft found six things, all
    fixed: a wrapper added through `PRICE_IDS` alone was valued at its feed (it fails closed by feed now, and
    `WRAPPED_TOKENS` names such a wrapper); two tests passed with their property broken; the rate was read one
    call per wrapper (two calls now for all of an index's); a chain younger than the look-back compared a rate
    with itself; and the end-to-end test priced NVDAon by a catalogue that no longer holds it.
  - The fork suites on archive RPCs at their pinned blocks, which settles what the runs of 2026-11-18 and
    2026-11-21 left for an archive node: Ethereum's five and BNB Chain's, 62 tests, none failed or skipped
    (`IndexZap.fork` 12 of 12 with `testFork_mintWithUSDC`, `WeightedHub.fork` 6 of 6 with its two whole-list
    tests, `CheckToken.fork` 9 of 9, `MainnetAddresses.fork` 9 of 9, `Security.fork` 9 of 9, BNB Chain's 17 of 17),
    and the executor's 3 of 3. They ran again on the raised limit: 64 tests, none failed or skipped.
  - Two fork tests added that day drive the audit's escrow rule on mainnet Tether, whose owner destroys the
    contract's USDT on the fork: no newcomer's request or deposit pays for it (`Security.fork` 11 of 11).
  - The keeper's end-to-end test, 42 of 42 on a mainnet fork at block 26,441,062, before the keeper fixes below and
    not run since (its check that a fill mined past its deadline counts no strike has never run): the 29 checks of
    2026-11-18; WRP, an index of WETH and wGOOGLx wrapped the real way, started and filled, the wrapper kept and booked at its feed times its
    rate of 78.9; and the first requests any run has filled against real pools, a bound mint and a bound redeem
    request on one index in one `fillBatch`, each at its limit. Two faults of the test itself were found on the
    way. viem's wait for a receipt reads it again only when the block number moves, and a chain that mines on
    arrival moves it once, so a receipt missed at that one look timed the run out on a mined transaction: the test
    polls the receipt itself. And a run that is killed leaves its anvil on the port, which later runs then
    silently talked to: the test refuses to start while something answers there.
  - Six keeper findings of the red team of 2026-10-31, open since, fixed the same day
    (`audit/2026-10-31-red-team-ii.md`): a fill mined after the block it was sent for strikes nothing (RZ-15); a
    receipt the node could not be asked for leaves the fill in flight instead of scoring it replaced (RZ-6); a
    request forgotten on its fill is read once more, so a re-org that dropped the fill does not hide it (RZ-13);
    the subsidy budget is charged what a fill's floor lets it lose, and only for a fill that went out (RZ-16,
    RZ-9); and what a restock move that moved on within a round is about is left out of that round's plan, which
    is made from a node that may be a block behind (RZ-19). Mutants Z1 to Z6. Open from that record: RZ-8, RZ-10,
    RZ-11, RZ-20 and RZ-21, informational.
  - The restock's end-to-end test on the audit's changes: Base and Avalanche 29 of 29 each. Optimism 17 of 29: no
    route bought $1,430 of OP within `ROUTE_MAX_LOSS_BPS`, Uniswap v3's deepest OP pool there holding about
    $35,000 of USDC with OP near $0.07, so the buy and what follows it failed, on depth and not on code. Until
    the pools deepen or the restock has another venue there, OP's stock is the operator's to add. On that the
    owner took OP's copy off Ethereum's list the same day ("remove op for now"): 171 coins, its address kept in
    `MainnetAddresses` for a relisting, and the restock serves AVAX and AERO by default.
  - Gates on the candidate: 555 forge tests without an RPC, coverage 100% on every file, the mutation gate's
    218 mutants all killed, Aderyn and Wake silent, the executor's 86 tests with its fork suite, the bot's 251 unit
    tests and the filler's 17 in its harness.
  - RW-3 is not fixed, and the hub is unchanged. The rule noted on 2026-11-19 as the one to build, a fill under a
    quote restarting only `MIN_REBALANCE_INTERVAL`, is the first of the two the red team's record had withdrawn:
    every honestly quoted rebalance would then open its index to an unquoted auction a week later. The other
    rules, the owner and guardian, or the owner alone, starting a week after such a fill, give a role a start the
    state machine does not have today. Which rule, or none, is the owner's to choose.
  - The candidate's head is Coinbase's listing on Base, `e2508f7` (2026-11-22), after the Base deployment's `fd3ef11`;
    `src/` is as it was at `720a2f7`. On it the whole mutation gate ran again: 232 of 232 killed.
  - Not done: a push (the branch is local, so CI has not run on it); the app, which is pinned to the build
    Sepolia runs, `5b7635f`, and moves with a Sepolia deployment of this candidate, the deployer's keystore being
    the owner's; the keeper on BNB Chain, whose bot assumes a float of six decimals and twelve-second blocks; the
    external audit.
- **The Base deployment** was built on 2026-11-21 (the owner's call; `design/2026-11-21-base-deployment.md`). No
  contract under `src/` changed, and the release hashes did not move.
  - `script/BaseAddresses.sol` is Base's address book: sixteen coins (WETH, AERO, ZRO, and the copies Base's standard
    bridge mints of UNI, AAVE, MORPHO, FET, CRV, VIRTUAL, PENDLE, PEPE, GRT, COMP, SNX, 1INCH and RSR), each copy
    with the Ethereum token it names (`remoteOf`, `bridged`); USDC and USDT, six decimals each; both halves of the
    bridge; and Uniswap's Universal Router, PoolManager and V3 factory there.
  - How a copy was proven, each of three readings on chain: its `remoteToken()` is the coin's address in
    `MainnetAddresses`, its `bridge()` is Base's standard bridge, and the bridge's other half on Ethereum holds at
    least the copy's supply (`deposits(remote, copy)`). SHIB and EIGEN, which the bridge holds and for which no copy
    was found, LINK, whose Base token is Chainlink's own, and cbBTC are not listed.
  - `DeployChecks` pins chain 8453 by its id alone (`onBase`); `ConfigureWeighted` lists `V5_WHITELIST=base` there
    and nowhere else and pins its mint currencies; `CheckToken` takes `CHECK=base` and reads depth against WETH and
    USDC.
  - Found on the way: BNB Chain's router address has code on Base, so until this change the checks read a
    deployment on Base as BNB Chain's and stopped at BNB Chain's USDC address. Nothing could have been deployed
    wrongly. Mutants N6 to N10, all killed; N1, N2, N4 and N5 follow the rewritten lines (223 mutants in all).
  - The fork suite passed on Base's state that day, 11 of 11 at block 60,498,455, its pin: the tokens, every copy's
    two readings on Base's side, the three code hashes, the two replayed routers naming nothing, a deployment from
    the book, the list on a fresh factory, every coin through `CheckToken` as listable, an index of all sixteen
    issued in kind, rebalanced with real transfers and redeemed, `MintRequests` filled in USDC and USDT through
    bound requests, the zap minting and burning an index of WETH, AERO and VIRTUAL in USDC along two-hop routes on
    Uniswap's pools, and ether refused. Ethereum's five suites and BNB Chain's ran with it on archive nodes at their
    pins: 64 tests, none failed or skipped. The suite has 561 tests without an RPC, coverage 100% on every file.
  - CI passes `BASE_RPC_URL` to the test step; without that secret the Base suite skips. The archive key the other
    suites ran on has Base switched off, so the suite ran on a public node, which serves its pin only while the
    block is recent.
  - What it costs, said to the owner: Base has no stock; Base's bridge is a party to thirteen of the sixteen coins;
    Uniswap routes few of them, Aerodrome holding most of Base's depth; an index lives on one chain.
  - Not done: the owner Safe and the guardian's Safe on Base; the `BASE_RPC_URL` secret; a reading of who mints
    Base's USDT and can replace its code; the keeper on Base, which has no preset or executor there; the app.
- **Coinbase's coins and stocks on Base** (2026-11-22, the owner's calls: "add stocks on base also", then "add all
  coinbase wrapped tokens in base"; `design/2026-11-22-coinbase-on-base.md`). No contract under `src/` changed.
  - Base's list is thirty-two: the sixteen of 2026-11-21, the six Coinbase Wrapped coins (cbBTC, cbETH, cbXRP,
    cbDOGE, cbLTC, cbADA) and Coinbase's ten stock tokens (NVDAc, METAc, AAPLc, GOOGLc, AMZNc, MSFTc, MSTRc, SNDKc,
    SPCXc, TSLAc), all sixteen Custodial. cbBTC, refused the day before, is listed.
  - A stock token is a B20 token, a precompile of Base whose code is the byte `0xef`: Foundry before v1.8.4, this
    repository's pin among them, cannot execute one. `test/fork/BaseStocks.fork.t.sol` therefore asks the node: one
    `eth_simulateV1` deploys the factory of this build, lists WETH and the ten, creates an index of all eleven,
    issues it from real holders' tokens, rebalances it through an executor and redeems it, every balance exact.
    `CheckToken` sends such a token for review unread; `ConfigureWeighted` takes its decimals from the book on Base.
  - One token redeems for `multiplier()` shares, 1.0005 for NVDAc and 8 for SNDKc that day: whoever values a leg
    reads it, as a wrapper's rate.
  - Corrected: Backed's wrapper factory has deployed four wrappers on Base (wbCOIN, wbMSTR, wbNVDA, wbTSLA, over its
    older tokens), which the record of 2026-11-21 missed; they stay off the list, as on Ethereum, for want of a
    Pyth feed that names their tokens.
  - Found on the way: `CHECK=base` had never run. A `forge script` run on an OP Stack chain fails a call or a
    creation by an account without ether, so the check reverted before it read a token, and then read every
    transfer as failed; and a read of a token's symbol or decimals was unbounded in gas and size. Fixed in the
    scripts (`script/ScriptLists.sol`, `ScriptUtils`), mutants N11 to N19. The script run on Base then did not end
    within ten minutes on a public node, for a reason not found; the fork suite prints the same reports.
  - Fork suites on Base at block 60,529,140: `BaseAddresses.fork` 12 of 12, an index of the twenty-two other tokens
    among them, and `BaseStocks.fork` 2 of 2.
  - Not done: the stock tokens' roles read from the chain; a stock through the builder, `MintRequests` or the zap;
    the node-run suite in CI; the keeper and the app on Base; the legal reading (Coinbase offers the stocks outside
    the United States only).
- Before any mainnet: a Hermes plan that serves the keeper its feeds (its price source is its own business now, and
  no contract waits on it); a run of the fork suites; an external audit (the red
  team of the oracle-free mechanism ran on 2026-11-14), then `DeployWeighted`'s release hashes fixed at the
  audited commit (CF-5); the 26 attestations and RAY's update; the platform's fee policy and the legal reading. No
  Pyth plan, replay or Hermes settlement is needed any more. The two Universal Router
  files `IndexZap` and `BasketBuilder` compile, `IUniversalRouter` and `UniversalRouterCommands`, are declarations
  of our own since 2026-10-28 (they were copied under GPL-3.0 until then), so every file the four contracts compile
  is ours or MIT-licensed (`NOTICE`).

For more:
- `audit/2026-11-21-consolidated-audit.md`: the audit of 2026-11-21, every finding with its verdict, what was fixed,
  what was left and why, and what changed for integrators.
- `design/2026-11-10-oracle-free-rebalance.md`: the rebalance's spec since 2026-11-10: the rule, why it is safe,
  the auction, what a fill can take, and what is left.
- `audit/2026-11-10-oracle-retirement.md`: the review ids that went with Pyth, and every re-targeted test.
- `design/2026-10-05-custom-weights.md`: the v5 spec; its sections on Pyth describe the design that was replaced.
- `audit/2026-11-02-external-audit-package.md`: the external auditors' brief: the candidate commit, the scope, the
  roles, the properties, where to look first, and every earlier review's open ids.
- `design/2026-10-29-rebalance-state-machine.md`: the rebalance's eight states, the transition matrix, the clock's
  boundaries and the invariants, with the test and the mutants that pin each cell.
- `design/2026-10-29-settlement-vectors.md` and `design/2026-10-29-settlement-proofs.md`: the model, vectors and
  z3 proofs of the arithmetic that priced by Pyth, retired on 2026-11-10; the method is the one the new model keeps.
- `design/2026-10-18-pre-mainnet-readings.md`: OP-PIP-132, Ondo's corporate actions, the copies left to attest, the
  owner's calls of 2026-10-18 and the source reading of the 2026-10-10 cohort.
- `design/2026-10-10-one-index-wormhole-legs.md`: the one-index decision, the count of the top 300, the trust table
  and the steps to mainnet.
- `design/2026-10-05-wide-asset-support.md` and `design/2026-10-05-token-admission-report.md`: the lists and the
  admission check.
- `design/2026-09-30-v4-stage-a-spec.md` and `ARCHITECTURE.md`: the Stage A design `WeightedHub` keeps.
- `README.md`: the overview. `docs/`: integration, known limitations, assets, design decisions, deployment and
  development. `design/product-brief.md`: the brief the product was built from.

## Commands

```bash
forge build --sizes --deny warnings  # compile as CI does: a compiler warning fails it; lint findings print but pass
forge lint -D notes          # lint gate CI runs: fails on any warning or note
forge fmt                    # format; CI runs `forge fmt --check`
forge test                   # unit + fuzz + invariant tests, no RPC needed; forge auto-loads .env, and a MAINNET_RPC_URL
                             # there makes the fork suites run too (archive node, or FORK_BLOCK, or --no-match-path 'test/fork/*');
                             # an RPC that cannot serve the pinned block fails with that sentence, not a raw fork error
forge coverage               # must stay at 100% for every file (lines, statements, branches, functions)
python3 -I test/vectors/settlement.py > test/vectors/settlement.json  # after a change to WeightedMath: regenerates the exact
                             # model's vectors, which test/WeightedMath.vectors.t.sol replays; commit the model, the vectors and the change together
python3 -I test/vectors/proofs.py  # the proof's chain behind the settlement, checked in exact rationals (11 s, no dependency):
                             # rerun it after any change to the model
aderyn .                     # Aderyn on src/, configured by aderyn.toml: must report nothing; CI does not run it
python3 -I test/mutants/run.py  # the mutation gate: every mutant of test/mutants/mutants.json must be killed (CI runs it);
                             # --only M3,V8 runs some, --check only that every edit still applies; a mutant with
                             # "runner": "node" names a keeper/test/unit suite instead of a forge one
for c in IndexZap BasketBuilder MintRequests WeightedIndexFactory WeightedHub PythPrices; do forge inspect $c abi --json > abi/$c.json; done  # after an ABI change
forge test --root keeper     # the keeper's executor, its own Foundry project; CI also runs its fmt, build and lint
node --test keeper/test/unit/*.test.mjs  # the keeper bot's arithmetic, unit naming, settings, Hermes client and tx tracker (no dependency)
node --test keeper/test/harness/*.test.mjs  # the request filler against a fake chain; needs `npm ci` in keeper/ and the executor's build; not in CI

# mainnet fork tests (real tokens, Universal Router, V3 and V4 pools); skipped when the env var is unset.
# A rate-limited RPC throttles five suites in parallel: add -j 1.
MAINNET_RPC_URL=https://... forge test --match-path 'test/fork/*' -vvv
# public non-archive RPCs only serve recent state: pin near the head
MAINNET_RPC_URL=https://ethereum-rpc.publicnode.com FORK_BLOCK=$(( $(cast block-number --rpc-url https://ethereum-rpc.publicnode.com) - 8 )) forge test --match-path 'test/fork/*'

# the BNB Chain deployment's fork suite (real tokens, Universal Router, V3 pools); skipped when the env var is unset
BNB_RPC_URL=https://bsc-rpc.publicnode.com BNB_FORK_BLOCK=$(( $(cast block-number --rpc-url https://bsc-rpc.publicnode.com) - 8 )) forge test --match-path 'test/fork/BnbChainAddresses.fork.t.sol'

# the Base deployment's fork suite, the same way
BASE_RPC_URL=https://base-rpc.publicnode.com BASE_FORK_BLOCK=$(( $(cast block-number --rpc-url https://base-rpc.publicnode.com) - 8 )) forge test --match-path 'test/fork/BaseAddresses.fork.t.sol'

# the admission check, read-only, before any listing: one report per token for the Safe's signers
CHECK=wide forge script script/CheckToken.s.sol --fork-url $MAINNET_RPC_URL
CHECK=bnb forge script script/CheckToken.s.sol --fork-url $BNB_RPC_URL
CHECK=base forge script script/CheckToken.s.sol --fork-url $BASE_RPC_URL
```

Deployment, once on each chain, Ethereum, BNB Chain and Base: `script/DeployWeighted.s.sol`, which gives the guardian role
to that chain's guardian's Safe,
then `script/ConfigureWeighted.s.sol`, which lists each coin of `script/Listings.sol`; the owner then approves the
wallets that create indexes (`setApprovedCreator`), and nobody can create one before. `script/CheckToken.s.sol` reports on every token before its first
listing; `V5_WHITELIST=default` is the first four coins and `V5_WHITELIST=wide` the rest, 171 in all, on Ethereum;
`V5_WHITELIST=bnb` is BNB Chain's 116 and `V5_WHITELIST=base` Base's thirty-two. On chains 1, 56 and 8453 the deploy script resolves the router and the
stablecoins from that chain's address book and refuses any other address
(`DeployChecks.isPinnedChain`). Sepolia first needs its test market from
`script/testnet/SetupTestMarket.s.sol`.

## Definition of done for any change

1. `forge fmt --check` clean.
2. `forge build` clean, including `forge lint` (zero warnings and notes). Lint config lives in
   `foundry.toml` `[lint]`; each excluded rule has its reason in the comment block above the list. Do not
   add exclusions without a reason there. Prefer fixing code; use `// forge-lint: disable-next-line(<rule>)`
   or `disable-next-item(<rule>)` only for verified false positives, deliberate behaviour, or vendored code, with a
   one-line reason on the line above. The lint reads OpenZeppelin's internal `Math.mulDiv` as an external call.
   CI builds with `--deny warnings`, so a compiler warning fails it (A7-17).
3. `forge test` green. `forge coverage` at 100% for every file, including mocks and scripts.
   A change to an ABI or a struct the keeper reads (`MintRequests`, the hub, the factory, the builder) also runs the
   keeper's gates, as CI does: `forge fmt --check`, `forge build --deny warnings`, `forge lint -D notes` and
   `forge test` under `--root keeper`, and `node --test keeper/test/unit/*.test.mjs`. A draft of RW-7 that removed
   `fill(id, amount)` passed every gate of the root project and broke the keeper's build.
4. Fork tests green if the change touches `IndexZap`, the hub's rebalancing, routes, token behaviour, or anything
   router- or pool-related. Their summary must list the five Ethereum
   `test/fork/` suites and 0 skipped. `WeightedHub.fork.t.sol` alone took about an hour at the 91-coin list (171 since 2026-11-21, its whole-list index
   capped at `MAX_COMPONENTS`) on an archive RPC
   (Alchemy, Tenderly), nearly all of it the admission quotes on a cold RPC cache; a public endpoint prunes the state
   before it ends. They are also required when the deploy checks or `script/MainnetAddresses.sol` change, which
   `MainnetAddresses.fork.t.sol` and `Security.fork.t.sol` exercise. A change to the deploy checks, the zap, the swap
   engine or `script/BnbChainAddresses.sol` also needs the BNB Chain suite, `test/fork/BnbChainAddresses.fork.t.sol`,
   run with `BNB_RPC_URL`: CI runs it only once that secret exists, so until then it is run by hand. The same change,
   or one to `script/BaseAddresses.sol`, needs Base's suite, `test/fork/BaseAddresses.fork.t.sol`, run with
   `BASE_RPC_URL` under the same rule, and with it `test/fork/BaseStocks.fork.t.sol`, which needs a node that serves
   `eth_simulateV1`. With all three variables set, `forge test --match-path 'test/fork/*'` lists eight suites.
5. The Wake VS Code analyzer reports no errors or warnings on `src/`. Its reentrancy detector does not model reentrancy
   guards; the documented suppressions are on the `redeem` call in `IndexZap._burnBasket`, the `permit` call in
   `IndexZap._tryPermit`, the `redeem` call in `BasketBuilder.redeem`, and the clone's `initialize` call in
   `WeightedIndexFactory._initializeIndex`, which the creation fee's transfer now follows. v5 adds the executor callback in `WeightedHub`.
   RW-6 adds the `accrueFees` call in `WeightedIndexFactory.acceptCreator`, as a block (`wake-disable reentrancy` to
   `wake-enable reentrancy`), since forge lint's marker has to sit directly above that call and Aderyn's at its end.
   Aderyn (Cyfrin's analyzer, `aderyn .`, and its VS Code extension) reports nothing on `src/` either. `aderyn.toml`
   excludes the rules the design rejects, each with its reason, as `foundry.toml` does for lint; a verified false
   positive is marked where it stands with `// aderyn-fp-next-line(<detector>)` and its reason on the line above, or
   `// aderyn-fp(<detector>)` at the end of the line when forge lint's own suppression must stay directly above it. CI
   does not run Aderyn yet: run it before pushing.
6. Every testable finding of the security reviews keeps its regression test passing, named after its id. A test that
   covers two findings carries both ids. The id families:
   - v1 findings: by their v1 id.
   - v2 rebalancing findings: `R01`..`R23`.
   - The whole-repo audit of 2026-09-16: `XA..` (`audit/2026-09-16-whole-repo-audit.md`, triaged in
     `audit/triage.md`).
   - The logic review of 2026-09-18: `LR..` (`audit/2026-09-18-logic-review.md`).
   - The deep audit of 2026-09-19: `DA..` (`audit/2026-09-19-deep-audit.md`, triaged in
     `audit/2026-09-19-triage.md`).
   - The verification review of 2026-09-21: `VR..` (`audit/2026-09-21-verification-review.md`).
   - The security audit of 2026-09-23: `CR-M01`, `CR-L01`..`CR-L08` and `CR-I01`..`CR-I41`
     (`audit/2026-09-23-security-audit.md`, triaged in `audit/2026-09-23-triage.md`). These ids keep the review's
     prefix because M01, L03, L06, L08, I02, I03 and I09 to I12 are already v1 ids, so a CR test is named
     `test_CRM01_...`, `test_CRL03_...` or `test_CRI25_...`.
   - The red team of 2026-09-24: `RT-01`..`RT-25` (`audit/2026-09-24-red-team.md`), a test named `test_RT01_...`.
   - The internal red team of Stage A on 2026-09-30: `SA-01`..`SA-15` (`audit/2026-09-30-stage-a-red-team.md`), a test
     named `test_SA01_...`. SA-08 to SA-15 were fixed or recorded by documentation alone and have no test.
   - The internal review of v5's weighted index on 2026-10-05: `V5-M1`, `V5-M2`, `V5-L1`..`V5-L3` and `V5-I1`..`V5-I4`
     (`audit/2026-10-05-v5-review.md`), a test named `test_V5M1_...`. The record's status column names every test, and
     the ids fixed or recorded by documentation alone, which have none.
   - The logic review of 2026-10-07: `V5R-1`, `V5R-I1` and `V5R-I2` (`audit/2026-10-07-v5-logic-review.md`), a test
     named `test_V5R1_...` in `test/WeightedHub.rebalance.t.sol`. The informational ids are recorded by documentation;
     V5R-I1 is retired with Stage B.
   - The security audit of 2026-10-13: `CF-1`..`CF-8` (`audit/2026-10-13-security-audit.md`). CF-1's tests are
     `test_CF1_...` in `keeper/test/KeeperExecutor.t.sol`; CF-4's `test_CF4_...` in `test/CheckToken.t.sol` and
     `testFork_CF4_...` in `test/fork/CheckToken.fork.t.sol`; CF-5's
     `test_CF5_...` in `test/Scripts.t.sol`; CF-6's `test_CF6_...` in `test/Repo.t.sol`; CF-7's the node test named
     `CF-7: ...` in `keeper/test/unit/math.test.mjs`. CF-3 is recorded by documentation alone. CF-2 and CF-8 are
     retired with THORChain.
   - The security audit of 2026-10-16: `XS-1`..`XS-18` (`audit/2026-10-16-security-audit.md`), a test named
     `test_XS1_...`. The record's status column names every test: the hub's in `test/WeightedHub.fees.t.sol`,
     `test/WeightedHub.rebalance.t.sol` and `test/WeightedHub.invariant.t.sol`, the builder's in
     `test/BasketBuilder.t.sol`, XS-17's in `test/Repo.t.sol`, the keeper's in `keeper/test/KeeperExecutor.t.sol` and
     the node tests named `XS-5: ...` and so on in `keeper/test/unit/`. XS-18 is recorded by documentation and the R11
     test's entry points, thirteen since 2026-11-21.
   - The red team of 2026-10-18: `RX-1`..`RX-67` (`audit/2026-10-18-red-team.md`), a test named `test_RX8_...`, and a
     node test named `RX-1: ...` in `keeper/test/unit/`. The record's "Status of the fixes" names every test; the ids
     fixed by documentation alone, the listing calls and the off-chain readings have none.
   - The review of the restock change on 2026-10-25: `RS-…` (`audit/2026-10-25-restock-review.md`), a test named
     `test_RS1_...` in `keeper/test/KeeperExecutor.t.sol` and a node test named `RS-1: ...` in `keeper/test/unit/`. The
     record's status table names every test.
   - The rebalance review of 2026-10-28: `RB-1`..`RB-5` (`audit/2026-10-28-rebalance-review.md`), a test named
     `test_RB1_...` in `test/CheckToken.t.sol`, and `test_RB2_RX12_...` and `test_RB3_...` in
     `test/WeightedHub.rebalance.t.sol`. RB-4 is fixed by documentation alone; RB-5 is informational and open.
   - The review of 2026-10-31: `AU-1`..`AU-3` (`audit/2026-10-31-review.md`), a test named `test_AU1_...` in
     `test/WeightedHub.fees.t.sol`, and `test_AU3_...` in `keeper/test/KeeperExecutor.t.sol`; AU-2's tests went with Pyth
     on 2026-11-10.
   - The red teams of 2026-10-31: `RY-1`..`RY-9` (`audit/2026-10-31-red-team.md`) and `RZ-1`..`RZ-33`
     (`audit/2026-10-31-red-team-ii.md`), both drafted with `RT` ids, which the red team of 2026-09-24 holds. A test
     named `test_RY1_...` in `test/IndexZap.t.sol`, `test_RZ23_...` in `keeper/test/KeeperExecutor.t.sol`,
     `test_RZ24_...` in `test/Scripts.t.sol` (RZ-26's, in `test/GuardianRelay.t.sol` and `test/Scripts.t.sol`, went
     with the relay on 2026-11-10), and node tests named `RY-6, RZ-1: ...`, `RZ-2, RZ-22: ...`, `RZ-5: ...`,
     `RZ-6: ...`, `RZ-15: ...`, `RZ-16: ...`, `RZ-19: ...` and `RY-8: ...` in `keeper/test/unit/` (RZ-26's went with
     the relay too; RZ-13's is in the harness, which CI does not run), RY-8's with its mutants Y1 and Y2 and
     those fixed on 2026-11-21 with Z1 to Z6. Each record's
     "Status of the fixes" names every test; the ids fixed by documentation, the open ones and the keeper's wiring
     without a unit harness have none.
   - The protocol documentation review of 2026-11-01: `PD-1`..`PD-14` (`audit/2026-11-01-protocol-docs-review.md`),
     node tests named `PD-1: ...` in `keeper/test/unit/` (the restock's Solana, Sui, Aptos, in-flight, journal,
     attestation, advance, attest and signer-home suites), each with its mutants P1 to P24 in
     `test/mutants/mutants.json`. The record's "Status of the fixes" names every test; PD-14, a dashboard setting, is
     fixed by documentation alone.
   - The red team of 2026-11-14: `RW-1`..`RW-10` (`audit/2026-11-14-red-team.md`), a test named `test_RW1_...`:
     RW-1's and RW-8's in `test/WeightedHub.rebalance.t.sol`, RW-6's in `test/WeightedHub.fees.t.sol`, RW-2's and
     RW-7's in `test/MintRequests.t.sol`, RW-9's in `test/IndexZap.t.sol` and, for the builder's half, in
     `test/BasketBuilder.t.sol`, where RW-10's are too, with their mutants W1 to W29. The record's "Status of the
     fixes" names every test; RW-3, RW-4 and RW-5 are recorded by documentation alone.
   - The audit of 2026-11-21: `CA-H1`, `CA-H2`, `CA-M1`..`CA-M19`, `CA-L1`..`CA-L12`, `CA-R2-01`..`CA-R2-20` and
     `CA-S01`..`CA-S08` (`audit/2026-11-21-consolidated-audit.md`). The ids are the reports' own under the prefix
     `CA`, kept for the reason the CR ids keep theirs. A test is named `test_CAH1_...`, `test_CAM4_...`,
     `test_CAS01_...` or `test_CAR215_...`, and a node test `CA-M7: ...`: CA-H1's and CA-M6's in
     `keeper/test/KeeperExecutor.t.sol`; CA-H2's and CA-M1's in `test/MintRequests.t.sol`, CA-H2's builder half,
     CA-R2-15's and CA-R2-16's in `test/BasketBuilder.t.sol`; CA-S01's in `test/WeightedHub.t.sol`, CA-S02's in
     `test/WeightedHub.rebalance.t.sol` and `test/WeightedHub.states.t.sol`; CA-H2's and CA-M1's on mainnet
     Tether in `test/fork/Security.fork.t.sol` (`test_CAH2_CAM1_...`, `test_CAH2_...`); CA-M4's in `test/Scripts.t.sol`;
     CA-R2-17's and CA-R2-18's in `test/CheckToken.t.sol`; the bot's, the restock's and the checker's in
     `keeper/test/unit/`, with their mutants C1 to C43. The record's "Status of the fixes" names every test, the
     ids fixed by documentation alone, the ones left as they are, and the wiring fixes that have no unit suite
     (CA-M8, CA-R2-04, CA-R2-11, CA-R2-20, CA-L12).
   - The skills audit of 2026-10-04: `A7-08`, `A7-12`, `A7-13`, `A7-17`, `A7-18`, `A7-22`, `A1a-05` and `A1a-06`, the
     eight of its findings still open on `main`, fixed on 2026-10-25 (`audit/2026-10-25-skills-audit-port.md`), a
     test named `test_A708_...` or `test_A1a05_...`. The record's status table names every test.
   - Stage B's families are retired in full with Stage B (`audit/2026-10-07-stage-b-retirement.md`): the Stage B red
     team's `VLT`, `HUB`, `MOD`, `BNB`, `FAC` and `SOL` ids, the TRON review's `TRN`, the logic review of 2026-10-02's
     `LG`, and `BLS-1`. No test carries them, and none may be restored.
   - The swap-venue review of 2026-10-06's `SV` ids (`audit/2026-10-06-swap-venues-review.md`) are retired in full:
     SV-I3 and SV-I4 with THORChain (`audit/2026-10-14-thorchain-retirement.md`), SV-1, SV-I1 and SV-I2 with
     PancakeSwap (`audit/2026-10-14-pancakeswap-retirement.md`). No test carries them, and none may be restored.

   Find a test by its id. Most v1 and R tests are in `test/Security.t.sol` and `test/fork/Security.fork.t.sol`, on
   `WeightedHub` indexes. The hub and factory ids `audit/2026-10-06-v4-retirement.md` re-targets are in the weighted
   suites (`test/WeightedHub.t.sol`, `test/WeightedHub.rebalance.t.sol`, `test/WeightedIndexFactory.t.sol`), the R
   tests that drive the auction directly (R04, R08, R10, R11, R14 to R16, R21) among them. Some ids no contract test
   can reach:
   - L06 and FR06 are `test_L06_checkOwner` and `test_FR06_checkGuardian`, in `test/Scripts.t.sol`, with the other
     deploy-script ids (XA-07, XA-25, XA-38, XA-39, XA-47, SA-06, CR-I36, CR-I37, A7-08) and RT-25; FR05 is
     `test_FR05_*` and A7-22 `test_A722_*`, in `test/ConfigureWeighted.t.sol`.
   - I09, I10, I11, L08 and FR04 are in `test/Repo.t.sol`: the known-limitations section, the pinned compiler, the
     pinned CI toolchain and required fork RPC, and the dependency lock against `.gitmodules`. CI also compares the
     committed submodule commits, which needs git.

   Every XA, LR, DA, VR, CR, RT and SA test sits in the suite of what it checks, and in `test/Repo.t.sol` when what it
   checks is a repository file.

   Some ids have no test of their own; each report's triage gives the evidence:
   - XA-19 to XA-21, XA-32 to XA-37, XA-41, XA-63 and XA-65 changed only tests and mocks, or refactored without
     changing behaviour.
   - DA-12, DA-21 and DA-23 have no code fix.
   - Findings fixed by documentation alone have none, among them VR-05, RT-02, RT-07, RT-08, RT-09, RT-11 and RT-18.
     RT-20 was already a known limitation.

   Seven records list the ids whose mechanism is gone, with the test that went and the property, if any, that survives:
   - `audit/2026-09-22-v3-retirement.md`: the move from Uniswap V3 prices to Chainlink.
   - `audit/2026-09-30-v4-stage-a-retirement.md`: Stage A's removal of every price. It retires 31 tested ids in full,
     retires CR-I36, CR-L08 and VR-06 in part, and names the test of every re-targeted id.
   - `audit/2026-10-06-v4-retirement.md`: the deletion of v4's market-cap hub and factory for v5. It retires 13 tested
     ids in full (the band's and the supply batches'), retires LR-04, LR-05 and RT-15 in part, and names the v5 test
     of every re-targeted id. A second section retires six more with `ConfigureWhitelist`, CR-M01 among them.
   - `audit/2026-10-07-stage-b-retirement.md`: the deletion of Stage B. It retires 31 ids with a Solidity test in
     full, the Rust and Move tests of the vault chains with them, V5R-I1, and RT-24 in part.
   - `audit/2026-10-14-thorchain-retirement.md`: the removal of the THORChain planner. It retires CF-2 and CF-8, whose
     node tests went with it, and SV-I3 and SV-I4, recorded by documentation.
   - `audit/2026-10-14-pancakeswap-retirement.md`: the removal of the zap's PancakeSwap legs. It retires SV-1, whose
     unit and fork tests went with them, and SV-I1 and SV-I2, recorded by documentation.
   - `audit/2026-11-10-oracle-retirement.md`: the removal of Pyth for the oracle-free rebalance. It retires V5-L1,
     V5-M1, V5R-1, DA-01, RB-3, RX-3, RX-18, RX-27, AU-2 and RZ-26 in full, and names the test of every re-targeted id
     (V5-I4, V5-M2, V5-L2, RX-15, R04, R14, R08 and their neighbours).

   The ids tested at `v3.0.0`, less those tested at Stage A, are exactly the ids the Stage A record retires in full;
   the ids tested at `8e6148b`, less those tested at `4f40b67`, the v4 record's first section; those at `22d532a`,
   less those tested after it, its second; those at `04e936b`, less those tested after it, the Stage B record's; and
   those at `922da1d`, less those tested after the oracle-free rebalance, the oracle record's ten. A
   change that removes an id's last test adds its row to a retirement record in the same commit. Do not restore a
   retired id's test against the new design; if the property matters here, it gets a new id from the review of this
   surface.

CI enforces items 1 to 5, Aderyn aside: fmt, build, `forge lint -D notes`, tests, 100% coverage on every file and
`wake detect all src`. It also fails on a committed file that names a path on its author's machine. The fork suites run
on every push from this repository, because the test step passes the `MAINNET_RPC_URL` secret unconditionally. On `main`
and on pull requests into it the secret is also required, so a missing one fails the run rather than letting the suites
skip. Check a run's test summary rather than assuming. Run everything locally before pushing. A pull request from a
forked repository gets no secrets, so its fork suites skip, and a maintainer re-runs them before merging.

## Layout

`ls` and each file's header comments show what lives where, and README.md's Repository structure gives the tour. Two things
the tree does not say: `script/testnet/` (the Sepolia test market) never deploys to a mainnet; and `keeper/` is the keeper bot with its executor contract, a Foundry project of
its own with its own tests (`keeper/README.md`): it starts and fills auctions, fills `MintRequests` requests at their
limits (since 2026-10-16), serves coins without a Uniswap route from the executor's stock, and holds no role in the
protocol. Anyone may run one; its key is the keeper's own hot key, never
the owner's or the guardian's. Its restock service (`keeper/restock.mjs`, `keeper/restock/`) runs beside it with the
treasury's key, also never the owner's or the guardian's. Its invariant checker (`keeper/invariants.mjs`,
`keeper/invariants/`, since 2026-11-01, the logic-hardening plan's step 6) holds no key: it reads every index, `MintRequests`
and the basket builder each round and reports any property that does not hold, the hub's invariant on the recorded
units and scale it reads from storage (`HUB_STATE_SLOTS`, pinned by `test_theCheckersHubSlotsAreTheHubs`) among them.

Deleted on 2026-10-13 as unused, and recoverable from git at `f83dcab`: the v4 hackathon demo (`demo/`), the reviews'
PoC tests (`audit/poc/`, which the audit records still cite), v4's market-cap analysis scripts (`design/analysis/`), the
v4 architecture PDF with its builder (`design/build_pdf.py`), the BNB Chain deployment (`script/BnbChainAddresses.sol`,
its list and fork suite), and the design records of retired designs and research (v4's hybrid architecture, Stage B's
spec and interfaces, Stage C, the chain and L2 research, the hackathon plan, the two-chain decision), which the audit
records also cite. Deleted on 2026-11-09 for the same reason, and recoverable from git at `922da1d`: the probes of the
red teams of 2026-10-31 (`audit/poc/`, which their records cite) and the source of the flow video (`docs/video/`).

## Design rules that must not be broken

- **Nothing reads a price.** No contract reads a feed, a pool's price or an oracle, by any name: not a
  rebalance, not an issue, a redeem or a claim (`test_V5I4_noContractNamesPyth`, `test_A713_noContractReadsAPrice`).
  A rebalance is safe on units alone. So no feed can block an exit, misprice a mint or set the terms of a
  rebalance, and nobody's keys stand between the holders and their coins. Do not make the design's safety depend on
  a price: it needs none. Valuing an index is the app's job, off-chain. The zap swaps, but it reads no price either:
  it enforces the limits its caller sets.
- **A quote can only refuse.** The one place a price enters a contract is the quote the owner or guardian may post
  with a start (`startRebalance(keepMask, prices, tolerance)`, the owner's call of 2026-11-10, after Reserve's price
  ranges): prices of the caller's own, fixed at the start, never read from anywhere. A fill of that proposal must
  clear the bar as any fill and must also bring in, at those prices, at least `1 − tolerance` of what it takes out
  (`WeightedMath.quoteCheck`, `BelowQuote`). Both checks must pass, so a quote that is wrong, stale or hostile can
  stop its own proposal from filling, which a cancel already can; it can make no fill worse than a start
  without one allows. Keep it that way: never let a quote accept a fill the bar refuses, replace the bar, outlive
  its proposal (mutant Q2), or reach an issue, a redeem or a claim. What it buys: a lone executor keeps at most the
  tolerance of what it trades, not the index's distance from its weights. That is counted at the quote's prices,
  which are fixed at the start: after the market moves, an accepted fill can cost the index the tolerance and that
  move on top, never more than the bar allows. Say so wherever the tolerance is described (CA-M5). Its limits: a stranger's start carries
  none, so the guardian replaces such a proposal within its six hours; the tolerance has to cover six hours of
  market, or the proposal expires unfilled (the spec's section 10); and one thing it can do that a cancel cannot: a
  quote that refuses every trade worth making still passes a fill that shrinks no leg, so the role that posted it
  can settle a sliver and restart the index's whole interval, up to 91 days (RW-3, a known limitation).
- **The executor names the units, and the index checks a gain.** `executeRebalance(newUnits, data)` settles at the
  units its caller names. `WeightedMath` accepts them when every leg is inside its unit caps and
  `⌊Σ w_i · L(x_i) / 10,000⌋ ≥ bar`, with `x_i` the leg's relative change in units, rounded down, and
  `L(x) = x − x²/2 + x³/3 − 3x⁴/10`, rounded down. `L(x) ≤ ln(1 + x)` on `[−0.2, 1]`, so an accepted fill never
  lowers the weighted product of the units, and at any prices the index is worth at least `e^(bar − D)` times what
  it was, `D` its distance from its weights at those prices (`design/2026-11-10-oracle-free-rebalance.md`, section
  3). Do not replace `L` by anything that can exceed the logarithm on the capped range, nor widen the caps past the
  range the lemma covers: the margin at `x = −0.2` is three millionths. `L` is not the logarithm, so the fill that
  scores highest is close to the one that puts the index on its weights, not exactly it: do not write that it is
  (CA-S07). The keeper names its units on `L` itself, by its slope, for the same reason (CA-M7).
- **The bar is on the whole index's gain.** It starts at `BAR_MAX` (a half), halves every `BAR_HALF_LIFE` (12
  minutes) along a straight line, rounds up, and never reaches zero. Do not turn it into a premium on the traded
  amount: with the executor choosing the trade, a premium is won by the smallest trade, and the index would never
  rebalance. A fill that changes nothing has no gain, so none can restart the rebalance interval for free (V5-L2).
- **A fair price needs a bidder, and without one the holders lose the distance.** Executors compete by filling
  earlier, at a higher bar. With an honest one bidding, ours first, holders lose only its costs. A lone executor at
  the last second takes the index's distance from its weights out of the holders' value: what a fee-less
  constant-weight pool loses to arbitrage, and no more (the spec's Theorem 2). On the exact model that is 0.48% of an
  index after one coin of four rose a quarter, 5.0% in one fill after one coin of two doubled, 8.7% after it tripled.
  Say so wherever the design is described: do not call it harmless or "never the holders' principal", as the first
  records of 2026-11-10 did, and do not claim the price is fair without a bidder.
- **An index created off its weights can be drained by its creator, so only approved wallets create.** Units and
  weights are the creator's to name, and no contract can compare them without a price. A creator can name units far
  from the weights, let others mint, and fill its own auction at the last second: 15.5% of a 50/50 index created
  90/10 by value in one fill, and at the worst a fifth of an index per fill, every interval. On chain only
  `MAX_TURNOVER` bounds it. That is why `createIndex` is open only to wallets the owner approved (restored on
  2026-11-10 for this reason): do not reopen creation without an answer to this. The team creates on the weights, at
  the app's prices, and the app still shows every index's coins against its weights: an approved wallet that named
  units off them would make such an index all the same.
- **Weights and constituents are fixed at creation,** two to two hundred components, so no listing or delisting
  reaches an existing index. The CREATE2 salt commits to every component's token, units and weight, and to the
  index's config: its fee rates, referral share and rebalance interval
  (LR-05: never switch back to CREATE). The gate and the listing flag are not terms of the index and not in the salt.
  A component starts with at least `MIN_RAW_UNITS` and at most `maxUnitsOf(token)`: `MAX_WHOLE_TOKENS` (1e9) whole
  tokens per share, never above `MAX_UNITS`, so a wei-share backs a negligible amount and no fee's rounding to whole
  wei-shares is worth anything (RX-5).
- **The caps count units, never value.** A fill leaves a component with at least `1 − MAX_TURNOVER` (four fifths)
  of its own units, rounded up, and at most `1 + MAX_GROWTH` (twice) of them, whatever the executor offers. So a coin
  anyone can mint for nothing draws a bounded share of the other legs per fill (a 10% coin, at most 5.8% of the
  rest), and nothing a market does widens a cap (V5-M2, RX-15). A kept leg keeps its units exactly.
- **The settlement's rounding.** Every rounding goes against the executor: a leg's change and its score round down
  (toward minus infinity), the gain rounds down, the bar and the lower cap round up, an amount rounds down when it
  leaves and up when it comes back. The mutants worth rerunning are committed (`test/mutants/mutants.json`, V1 to
  V24 and the hub's H): each rounding flipped, each cap dropped, the bar's rounding, start and half-life, the
  score's terms, the empty supply, and the backing post-check's (the claims dropped from the backing term, only the
  bought legs re-read, a shrinking leg paid as a difference of floored backings). The settlement vectors
  (`test/WeightedMath.vectors.t.sol`) kill the arithmetic's; run them again after any change to `WeightedMath`.
- **An index under one whole share does not rebalance.** Below `SHARE_UNIT` of supply a fill reverts
  `NothingToRebalance`, and the preview with it, so nobody moves an empty or a dust index's units for nothing (R14,
  XA-27, RW-1). A fill's gain reads the units alone while its amounts scale with the supply, so on a few raw
  shares every amount going out floored to zero, and a fill that doubled a leg cost one raw unit. The line is one
  share because the factory sizes its unit bounds per whole share. What is left is a known limitation: whoever
  holds an index's whole supply, a share or more, pays every fill to itself and can still walk the units over
  several intervals, its own basket locked in the index, since no contract reads a price. The app answers by
  showing an index's coins against its weights, and `MintRequests` by filling a request only at the basket it was
  made on (RW-2). Do not lower the line: a fill's cost falls with it.
- **A collapsing coin is still bought.** Fixed weights keep buying it, at most doubling its units per fill (RX-15),
  and units beyond `uint96` stop the fill rather than wrap, the preview with it (RX-61), until the guardian keeps it
  (V5-L3, a known limitation).
- **An issuer's corporate action is not accounted for.** Units are fixed per share and amounts come only from supply
  and units, so tokens an issuer mints to holders, as a split paid in tokens would be, stay in the index owned by no
  share, and a burn leaves that leg below its backing; a token that stops being one share misprices a leg priced at the
  share's feed (CF-3, a known limitation). Do not add a path that pays out balances to cover it. What the hub does
  check: issue refuses while a leg's balance is below the backing of the shares already issued plus its open claims, as
  after an issuer burned the index's balance, so no new deposit refills the hole for earlier holders (RX-8); and a fill
  that grows a leg must leave the index able to send that leg, measured by sending itself one raw unit, so a token that
  blocks only its sender, as Tether Gold's does, cannot have good legs moved into a leg nobody can take out (RX-12).
  An issue makes the same probe on every leg it pulls (`_checkCanSendOut`, RW-8; until 2026-11-14 the check was the
  app's alone, RZ-25): a deposit into a leg the index can no longer send reverts `CannotSendOut` instead of becoming
  a claim nobody can pay. So a token that refuses a transfer to oneself, or charges for one, can be neither bought
  by a fill nor issued. After a burn the index still pays amounts: redeems and claims on that leg are paid in full,
  first come, first served, until what is left runs out, and no part of it is set aside for the claims recorded
  before the burn (CA-M3, a known limitation: sharing a loss out would need a share of a balance). A claim larger
  than what is left is collected in part (`claim(token, to, amount)`, CA-S01).
- **The notice is 2 hours.** `WeightedHub`'s `REBALANCE_DELAY` is 2 hours: the notice is for executors, not for
  holders' exits. `AUCTION_DURATION` is 4 hours, the bar's twenty halvings; the math's must equal the hub's
  (`test_theMathConstantsAreTheHubs`). The
  rebalance interval is the index's own, chosen at creation within [`MIN_REBALANCE_INTERVAL`, `MAX_REBALANCE_INTERVAL`]
  = [7, 91] days (the website's weekly to quarterly cadences; V5R-I2 set the floor). A fill with a keep mask restarts
  only `MIN_REBALANCE_INTERVAL`, for any start (`earliestRebalance()`, XS-3): a guardian's sliver behind a mask cannot
  hold the index off for a quarter (one under a quote and no mask can, RW-3), and a keep can be renewed a week on.
  The cost, accepted: the owner or
  guardian can run keep-mask fills weekly on a quarterly index, each within the unit caps and above the bar. A cancel, or an auction that
  expired unfilled, holds strangers off for `REBALANCE_DELAY`, so the owner and guardian get the first restart;
  `canStartRebalance` answers whether strangers may, and false for a clone that was never initialized (DA-22; CR-I02
  for the second after an expiry).
- **Value-bearing amounts are in-kind.** The hub only ever moves amounts derived from supply and units: issue, redeem,
  claims and rebalance settlements. Never compute an amount from balances (balances only verify), and never add a
  share price to the hub. `_backing(shares, units, scale, rounding)` is the one place that turns shares and units
  into an amount. No share can be sent to the index itself or its factory: `_update` refuses both (CR-I01, RT-21).
- **Fees are shares, never components** (built 2026-10-14, `design/2026-10-14-mainnet-engine-research.md`, section
  5.6, overturning the no-fee call of 2026-09-30 because the website charges them). An index charges its creator's rate
  (0 to `MAX_CREATOR_FEE_BPS`, 100, the creator's choice) plus the platform's (0 to `MAX_PLATFORM_FEE_BPS`, 25, the
  factory's policy when the index was created) on every issue and every redeem, in basis points of the shares. A
  minter's deposit backs the fee's shares on top of its own (`previewIssue` sizes for the gross, rounded up); a burner's
  fee is minted to the recipients out of the shares it burns and it is paid the net backing, rounded down. Every share
  stays backed by the deposit that minted it, so the invariant is untouched. The recipients come from the factory at
  each call (`feeTerms`): the index's creator (`creatorOf`, which the creator can offer on and the new creator must
  accept, RX-22) and the platform recipient;
  a referrer named at mint takes `referralShareBps` of the platform's part, so a self-referral discounts only the
  platform's (RY-3, RW-4: open, the fee policy's question). Only an issue and a redeem charge these: a fill that
  grows every leg adds to the index for no entry fee and passes no gate, which is worth doing only to a holder of
  nearly the whole supply, since the rest is shared with the others (RW-5, recorded).
  A recipient that could not hold shares is replaced (the creator by the call's `to`, the platform's part
  folded into the creator's), so no recipient can block a mint or an exit. Rates are fixed per index; the policy
  reaches only later indexes, and a creator names the highest platform fee it accepts (`PlatformFeeTooHigh`). The
  creation fee, in ether, is forwarded whole in the same call.
- **A streaming fee is a unit scale** (built 2026-10-16, the record's option B). An index charges its creator's yearly
  rate (0 to `MAX_CREATOR_STREAMING_BPS`, 500, the creator's choice) plus the platform's (0 to
  `MAX_PLATFORM_STREAMING_BPS`, 100, the policy when the index was created; a creator names the highest it accepts,
  `PlatformStreamingFeeTooHigh`), in basis points of the index's value per year, and in shares: every issue, redeem,
  settlement and `accrueFees` first mints the fee accrued since the last accrual, `supply · f / (1 − f)` shares for
  `f` the rate times the elapsed part of a year, split by the two rates and never to a referrer, and lowers `_scale`,
  the factor every share's recorded units carry, by `supply / (supply + minted)`; both round down, so the invariant
  holds and the dust stays with the holders. Nothing moves: the fee is ownership. `_backing(shares, units, scale,
  rounding)` is `shares · units · scale / 1e36`, and the previews and `components()` report at the scale an accrual
  now would leave (`pendingStreamingFee`). A settlement works on the recorded units, moves each leg's backing at the
  scale (`IWeightedMath.settlement` takes it), and writes units that carry the scale as the old ones did; no settlement
  resets the scale, since folding it in floored every leg and stranded up to `supply / 1e18` raw units of each, kept
  legs included, at every fill (XS-2). Do not bring the fold back. The scale therefore only shrinks, and an accrual
  that would shrink it to zero is not charged. Every accrual restarts the clock (`lastAccrual()`), one that mints
  nothing included: a clock kept on a supply too small for one share of fee charged the whole idle time to the next
  minter's deposit (XS-1); what the restart forgoes is under one share per call. A gap long enough for `f` to reach
  one is capped just under it, so the arithmetic answers and the last holder can leave.
  The creator is read at each accrual, so `acceptCreator` accrues the index before it writes the new one: what the
  role earned up to the handover goes to the creator who held it (RW-6). A change of the platform's recipient
  accrues nothing first, both recipients being the platform's.
  The scale pushed the settlement arithmetic out of the hub's EIP-170 budget into `WeightedMath`, a stateless contract
  the factory deploys with the implementation and the hub calls by STATICCALL (`MATH`); its constants are the hub's
  (`test_theMathConstantsAreTheHubs`), and the optimizer runs are 100 for the same reason.
- **A gated index issues only to its creator and allowed recipients.** The factory keeps the gate (`isGated`) and the
  allowlist (`isAllowedMinter`), both the creator's; the creator mints without an entry, a right that moves with the
  role (2026-10-27: on the website a private index's own creator could not buy it,
  `test_theCreatorMintsItsOwnGatedIndex`); the creator can open the gate for good (`openMinting`), never close it.
  The minter names the referrer, so the gate holds for it too: a referrer the gate would refuse as `to` is named
  nobody and the platform keeps its part (AU-1). The platform recipient takes its fee shares whatever the gate.
  Transfers and burns never read the gate, so the token stays an ERC-20 the zap and `MintRequests` can handle. The
  creator has no other power: not over components, rates, or anyone's shares.
- **Invariant:** for every component `i`,
  `token_i.balanceOf(index) >= floor(totalSupply * units_i * scale / 1e36) + totalClaims[token_i]`, with `scale` the
  streaming fee's factor (1e18 until a fee accrues). Rounding always goes the
  holders' way: issue rounds up and redeem rounds down; new units round up (DA-01); a claim is recorded only for an
  amount that stayed in the index; a rebalance moves each leg's change in required backing, rounded down when it
  leaves and up when it comes back, so an executor never collects rounding dust (SA-07). The rebalance post-check is the
  invariant with the new units, plus the whole of `amountsIn` on top of what the index held, so surplus from rounding
  or a donation stays with the holders. The invariant suite enforces this; keep it passing.
- **Holders can always leave.** `redeemSkipping` must keep working when any subset of components is frozen, claims must
  be payable once transfers resume, and neither the notice nor the auction ever freezes issue or redeem. A claim is
  booked to `to`, who receives every other component of that redemption, and `ClaimRecorded` names `to`, so a router
  redeeming on a holder's behalf does not strand the skipped components (DA-17). A claim is collected whole
  (`claim(token, to)`) or in part (`claim(token, to, amount)`, CA-S01), so what an issuer's burn left of a component
  can still be taken. There is no speed limit and no cap on a burn anywhere: a holder burns any amount at any
  time.
- **No admin power over funds, no rebalancing key.**
  - The factory owner proposes listings (behind `LISTING_DELAY`, 2 days) and guardian changes (behind
    `GUARDIAN_DELAY`, 7 days). Anyone can execute a proposal, but only within `PROPOSAL_WINDOW` (7 days) after its
    delay. The owner also delists, transfers ownership, and sets the fee policy (`setFeePolicy`: the platform's rate,
    the referral share, the recipient, the creation fee), which reaches only indexes created afterwards; the recipient
    can be neither zero, the factory nor an index.
  - The owner approves which wallets may create an index (`setApprovedCreator`, at once); `createIndex` from any
    other reverts `CreatorNotApproved`. The approval is read at creation and nowhere else: an approved wallet is
    bound by the whitelist and the fee caps, it has no power over an index's funds, and withdrawing an approval
    reaches no index that exists. The creator role of an index still moves to any account, approved or not
    (`test_theCreatorRoleMovesToAnAccountThatWasNeverApproved`). Do not let the approval gate an issue, a redeem, a
    rebalance or the handoff.
  - The guardian can: cancel pending listings; delist; cancel a rebalance; start one with a keep mask; start one before
    strangers may; and cancel a guardian change that would remove the role. It cannot block its own replacement.
  - A Safe cancels a rebalance by its id. `cancelRebalance(proposalId)` reverts `StaleProposal` unless the index's
    latest proposal is still that one; `cancelRebalance()` cancels whichever is pending when it lands. A Safe's
    transaction lands hours after it is signed, when the other role may have replaced the proposal its signers read
    with a start of its own, which a plain cancel then removed (CA-S02). The runbook's batches use the bound one.
  - The guardian is the guardian's Safe itself. `GuardianRelay` (RZ-26, 2026-11-02) existed because a start carried
    a Pyth update valid for one slot, which a Safe cannot land; a start is a plain call since 2026-11-10, and the
    relay is deleted.
  - There is no pause, no upgrade, no sweep, no renounce, no instant guardian change, and no keeper or bot role. Keep
    it that way.
  - `cancelRebalance` has no window and no rate limit. A hostile or compromised guardian can cancel each auction at its
    last second and hold rebalancing off while the index drifts from its weights. That stall is bounded by the owner
    replacing the guardian, which takes `GUARDIAN_DELAY` and which the guardian cannot cancel. It moves no funds, and
    holders redeem throughout. A cancel budget was considered and rejected (DA-12). A keep-mask start that leaves only
    a sliver moving can also restart `MIN_REBALANCE_INTERVAL` for everyone (XS-3 made that the bound: before, the
    sliver restarted the index's interval, up to 91 days), so the stall can outlast the guardian's replacement by up
    to `MIN_REBALANCE_INTERVAL`. A start with a quote and no mask is the longer stall: its sliver fill restarts the
    index's whole interval, up to 91 days, which the owner and the new guardian wait out too (RW-3).
    While a replacement is pending, the owner cancels the outgoing guardian's keep-mask
    starts, and monitors watch `RebalanceStarted` with a non-zero `keepMask` (RT-07). The owner has only
    `REBALANCE_DELAY`, 2 hours, to cancel one before the guardian's own executor can fill it at `eta`, so that cancel
    needs signers on call.
  - An expired proposal leaves `pendingGuardian`, `pendingGuardianEta` and `listingEta` set. The views that say
    whether a proposal is still executable are `guardianChangePending()` and `listingPending(token)` (DA-16).
  - **Listings.** A listing records a token's decimals, read from the token when it is proposed; they only bound
    the units an index may start with (`maxUnitsOf`). A relisting reads them anew and reaches only indexes created
    after it. A live listing excludes a second for the same token (`ListingPending`).
- **Only initialized clones issue, redeem or rebalance.** Keep the `onlyInitialized` guard on every function that mints,
  burns or touches a rebalance.
- **Executors are untrusted.** Tokens and the callback go only to `msg.sender`, every mutating entry point shares the
  reentrancy guard, and state is written before any rebalance transfer. `executeRebalance(newUnits, data)` settles
  the units named at whatever the supply in the settling block requires. The
  `executeRebalance(newUnits, data, maxAmountsIn)` overload bounds that, and
  reverts `RebalanceMovedOn` when the settlement has grown past what the caller will deliver. Issue stays open through
  notice and auction, so a dust issue can grief an executor sized from an off-chain simulation: the callback arguments
  are authoritative (DA-13). At `MAX_COMPONENTS` (200), every path of the hub and the factory fits a transaction under
  EIP-7825's 2^24 gas cap on mock tokens (`test_theMostComponentsFitOneTransaction`): `createIndex` about 13.3M,
  `redeemSkipping` with every component skipped 10.2M, `issue` 8.9M, a fill under a quote 8.8M with an executor that
  holds the tokens, `redeem` 7.5M, and a start with a quote 2.7M. Real tokens transfer dearer (an index of 171 of
  Ethereum's listed coins issues in kind for 10.5M and redeems for 7.0M on a fork, which
  `testFork_everyCoinIssuesRebalancesAndRedeems` requires to fit), and swaps for that many legs do not fit, so an
  atomic fill that wide needs an executor that already holds the tokens, or names new units for some legs only.
- **Two hundred is what the contracts carry, with a sixth to spare.** `MAX_COMPONENTS` is bounded by a transaction's
  gas, not by taste: creation compares every pair of components, so its gas grows with the square of the count
  (5.3M at 100, 13.3M at 200, 18.5M at 250, 56M at 500) and passes the cap near 234; at 500 issue, redeem and the
  fill each pass it too. The gas test lets no path at `MAX_COMPONENTS` pass five sixths of the cap: an index that
  exists must keep an exit that fits a transaction when a token transfers dearer than a mock or gas is repriced, as
  EIP-8037 reprices new storage on Sepolia (measured 2026-10-26, commit `20ed37a`, not merged: `redeemSkipping` of
  100 with every component skipped needed a limit of 23.1M there). Do not raise the limit without measuring every
  path again, never past the margin, and never past 256: a keep mask is one word. More than that needs creation,
  issue, redeem and the fill spread over several transactions, which is another design. An index too wide to issue
  with its own real tokens can be created and never minted, so its creator simulates `issue` first.
- **Keep mask.** Only the owner or guardian can pass one. A kept component must keep its units exactly: no fill of
  that rebalance may move it, which is the guardian's answer to a coin being minted without limit. An executor
  needs no mask to leave a component alone: it names that component's current units. Either way `executeRebalance`
  reads `balanceOf` only on a component that sends or receives something, so a component whose `transfer` or
  `balanceOf` reverts, or whose contract no longer answers at all, is skipped (DA-14, RT-01).
- **Leaving.** Once the auction is live, an executor watching the mempool can order its fill ahead of a public redeem
  or guardian cancel. An exit sent then pays that holder's share of the executor's take, like every other holder's, and
  no nonce can undo a haircut that landed first. Shares issued while a rebalance is pending share the haircut of any
  fill that lands after them, however the two are ordered (RT-02).
- **The hub takes no ether.** None of its entry points is payable, a start and both fills included
  (`test_noRebalanceEntryPointTakesEther`): nobody is paid for a price.
- **The zap is stateless and replaceable.** New UX features (aggregators, mixed-venue legs) go in a new or
  extended zap, never in the hub or factory. The app caps a zap basket at about 35 components, which is where 16.78M gas
  runs out. Since 2026-10-16 the zap's swaps run through `UniversalRouterSwaps`, the engine it shares with the basket
  builder: the venue, command, payment, spend-bound, unsold-input, V4-route and check rules below are the engine's,
  and the swap errors both raise are declared in `IXindexErrors`.
  - **USDC and USDT only** (the owner's call of 2026-11-18, which withdrew the ether entry points of 2026-10-29). A
    mint's `tokenIn` and a burn's `tokenOut` must be the zap's `USDC` or `USDT`, construction arguments
    `DeployWeighted` resolves from the chain's address book, else `NotAStable` before anything moves; the builder's
    buy and sell take the same two. No entry point is payable and the zap has no `receive()`. Do not bring back an
    ether path or a payout in any other token without the owner's call: an app that offers ether swaps it to a
    stablecoin outside the zap. The pass-through leg is then a stablecoin the index holds itself, which no listed
    index does (A7-22), and the rule stays for an index that would.
  - **Permits.** `mintWithTokenPermit` and `burnToTokenWithPermit` try an EIP-2612 permit for the whole amount
    pulled and accept one already submitted; USDT has none. Fiat and other-chain entry stay app-side and undecided.
  - **Venue.** It swaps through Uniswap's Universal Router, pinned to the 2.0.0 deployment, and nothing else (the
    owner's call on 2026-10-14). Each leg names exactly one venue: a packed `v3Path` or a hookless `PathKey[] v4Path`,
    never both and never neither, else `BadRoute(i)`; the pass-through leg names none.
  - **Commands.** The zap builds every command and every action itself and forwards nothing a caller supplied. The
    router's command set includes `TRANSFER` and `PERMIT2_TRANSFER_FROM`, which move a payer's funds, so passing
    calldata through would hand a caller the router's permissions.
  - **Payment.** It pays by pre-funding the router and appending `SWEEP` back to itself in the same `execute`, so
    nothing it sent can be left where anyone could take it. There is no Permit2 approval and no allowance to reset.
  - **Spend bound.** The sweep's minimum is zero, so it never fails a call. What bounds a leg's spend is the amount
    pre-funded. That is also the only bound on a V4 exact-output route that revisits `tokenIn`, since the pinned
    periphery does not hold such a route to its `amountInMaximum` (upstream #564; CR-I06, CR-I14).
  - **Unsold input.** The sweep returns the router's whole balance of the token, a stray one included. So what a hop
    brought back is measured as `balance + given - before`, never as what was spent (CR-L02), and the router's
    balance read before the pre-fund tells the stray from the hop's own unsold input (RW-9). The builder credits
    both to the seller's escrow (RX-45). The zap offers both to the recipient in one transfer; if the token refuses
    it, the zap sends the unsold part alone, which is the recipient's and must still arrive, and keeps the stray,
    which nothing can move again. So one raw unit a stranger left in the router no longer reverts the burn of a
    recipient the token will not pay.
  - **One balance, one address.** Every amount is a balance change read at one address. A pre-fund that lowers the
    balance a swap is about to be measured against (a sale hop's output or its leg's `tokenOut`, a buy's component)
    means two addresses write one ledger, and the swap reverts `SharedBalance` (RW-10): measured both ways the same
    tokens counted twice, and the builder paid the difference out of other users' escrows. Two shapes no probe
    sees, which the listing rule excludes: a buy leg with a budget of zero pre-funds nothing, and an index naming
    both addresses of one ledger is credited twice by `BasketBuilder.redeem`.
  - **V4 routes.** A V4 route must be hookless (`hooks == 0` and empty `hookData`). A hookless key cannot carry the
    dynamic-fee flag, so that one equality covers the flag bits too. `address(0)` is allowed only as an intermediate,
    because native ether must never reach the zap through a swap: it has no `receive()`, and takes ether from nobody.
  - **Checks.** The zap must: validate every route's endpoints; honour every leg's limit, including the pass-through
    leg (DA-15); check `expectedNonce`; measure what the user pays and receives as balance changes inside the call,
    never using tokens already in the zap; check each mint leg's delivered component balance against what the index
    needs (`ShortFill`), which is load-bearing, since the pinned periphery does not itself check exact-output delivery.
    A burn sells what the redeem delivered, measured as the zap's balance change, never `previewRedeem`'s figure
    (A1a-05).
  - **Burn legs.** It sells a V3 burn leg one hop at a time and sends every hop's unsold input to the recipient. A V4
    burn leg is a single multi-hop action, because inside one V4 action an intermediate partial fill leaves an unsettled
    credit and the leg reverts atomically. A route that comes back to the component can leave unsold input from a later
    hop too, returned the same way (CR-I07). Unsold `tokenOut` stays in the zap and is paid out.
  - **Never.** It must revert on transfer shortfalls, and never call `redeemSkipping` or `executeRebalance`. With
    `redeemSkipping` the zap receives the basket, so the claim would be booked to the zap and could never be collected.
- **The basket builder is the zap's stateful sibling** (built 2026-10-16, `src/BasketBuilder.sol`, the record's
  self-serve path for any size). The legs of a basket too wide for one transaction are bought over several `buy`
  calls into an escrow per caller and token (`escrowOf`), then issued in one `mint`; selling mirrors it: `redeem`
  into the escrow, `sell` the legs over several calls, `withdraw` what has no route, and `deposit` what has none to
  begin with. It has no owner, no upgrade and nothing to configure; a token in an escrow moves only on its owner's
  call; every amount is measured where it lands (a deposit and a redeem credit the balance increase, a buy what the
  engine measured delivered, a sale debits what it gave the router and credits back what the sweep returned), so the
  builder's balance of every token covers the escrows. A buy is sized by `previewIssue` at the call less the escrow, a
  stale quote reverts `StaleRebalanceNonce`, and a leg a rebalance left short is named by `InsufficientEscrow` for one
  more buy. The pass-through legs honour their limits (DA-15), the recipients are checked as the zap's (RT-21), and
  the builder never calls `redeemSkipping` or `executeRebalance` either. The widest basket, 200 legs, fits six buys
  and one mint under EIP-7825 (`test_theWidestBasketFitsInSixBuysAndAMint`, on mock pools).
  - **The escrows' total.** `totalEscrow[token]` is the sum of every user's escrow of a token, moved with each
    credit and debit. Only the token's issuer can put the builder's balance under it, by taking part of the
    balance. While it is under, a deposit, a bought leg or a redeemed leg of that token reverts `Underbacked`, so a
    newcomer's coins never pay an earlier escrow (CA-H2, RX-8's rule); what is left still leaves by withdrawal, sale
    or mint, first come, first served. A leg that is the paying stablecoin itself is checked again once the buy's
    refund has left, since the call's unspent stablecoin hid a shortfall from the check made at the credit. A
    sale's unsold input goes back to the escrow it left in the same call with no check. A withdrawal or a sale is
    never paid to the paid token itself (CA-R2-15), and a deposit that delivered nothing reverts (CA-R2-16).
  - **Errors.** Swap failures reach the caller unchanged. The router wraps a command in `ExecutionFailed` only when it
    dispatched it with a low-level call; swaps are internal calls, so what surfaces is the pool's own revert
    (`V3TooMuchRequested`, `V4TooLittleReceived` and their neighbours), which is why `IUniversalRouter` does not declare
    `ExecutionFailed`.
- **MintRequests holds only open escrows.** A requester escrows USDC or USDT for at least `minShares` of a factory
  index, or shares for at least `minOut` of a stablecoin. Anyone fills before the deadline, and the requester's limit is
  the only valuation: nothing reads a price.
  - No owner, no upgrade, nothing to configure. Every entry point shares one reentrancy guard. The contract never calls
    `approve`, and a filler pays the requester directly.
  - Every amount is measured where it lands. An escrow is the balance increase its request caused, so a USDT fee
    switched on at any time can never leave the last refund short. A fill must put at least the limit into the
    requester's balance, fee included. Each request is closed before any token moves. Nothing assumes a currency's
    decimals.
  - The requester may `cancel` at any time. After the deadline, which is at most `MAX_REQUEST_DURATION` (30 days) away,
    anyone may `refund` the escrow to the requester. A fill pays exactly what the filler sends, so any surplus over the
    limit goes to the fastest filler, which is why the app suggests limits. Stray tokens sent to the contract stay
    there, since nothing may take them.
  - A request fills only at the basket it was made on. It records the index's `rebalanceNonce`, and a fill reverts
    `StaleRebalanceNonce` once the index has settled a rebalance, for both kinds: a limit in shares set before a
    settlement buys another basket, and the filler of a redeem request would pay for shares the settlement
    re-denominated (RW-2). `cancel` and `refund` read no nonce, so a stale request's escrow always comes back.
  - A filler may name the request it priced. `fill(id, amount, expected)` reverts `RequestChanged` unless
    `keccak256(abi.encode(request))` is `expected`; `requestHash(id)` reports it, and it leaves the id out, so it
    follows a request a re-org renumbered. A filler hashes the request it priced: calling `requestHash` at fill
    time proves nothing. `fill(id, amount)` stays for a caller that reads the request in the same call, as the
    keeper's executor does (RW-7). Reading it there binds nothing by itself: the executor compares what it read
    with the hash its keeper priced, for a single fill and, folded in order, for a batch (CA-M6).
  - A requester may name the basket it priced. `requestMint(..., expectedNonce)` and
    `requestRedeem(..., expectedNonce)` revert `StaleRebalanceNonce` when the index has settled since the limit was
    set, before anything is escrowed; a request otherwise records whatever nonce the index reads when it lands,
    and its own fill check then lets it fill (CA-M1). The unbound two stay; the app uses the bound ones.
  - No request is taken into an uncovered escrow. `totalEscrow[token]` is the sum of the open escrows in a token,
    and a request reverts `Underbacked` while the contract holds less: after an issuer destroyed part of the
    balance, the deposit would pay the cancels and refunds of the requests whose own escrow is gone (CA-H2,
    RX-8's rule). Nothing but the issuer can lower the balance under the total, and only making the balance whole,
    by anyone, reopens that token. The requests the burn caught are refunded whole or not at all: do not add a
    partial refund without deciding who bears the rest.
  - The invariant suite holds the contract's balance of each token at exactly its open escrows plus donations, and
    `totalEscrow` at exactly its open escrows, under any interleaving with Tether's fee switch.
- **Checks-effects-interactions.** Emit events and write state before external calls where the data is available; make
  the call into a user-supplied address the last interaction when possible.
- **Standard ERC-20s only as components** (whitelist policy). `issue` rejects fee-on-transfer tokens by checking the
  received amount, and a token that refuses or charges a transfer of one raw unit to oneself by making it (RW-8). A
  token whose ledger two addresses write, a proxy beside a legacy address, is never listed: the engine refuses a swap
  measured across the two, but not an index that names both (RW-10).
  Do not whitelist USDC/USDT as components in scripts or docs; they are fine as mint/burn currencies.
  `ConfigureWeighted` refuses the deployment's own, `V5_USDC` and `V5_USDT` off Ethereum, as well as Ethereum's (A7-22).
  The policy wants 6 to 18 decimals, which matter only to display and to the unit cap at creation. The admission check is
  `CheckToken`, and the WBT rule (a token that can both blacklist a holder and destroy its balance is refused) stays its
  default. On 2026-10-10 the owner ruled that a blacklist is no bar to listing and admitted Tether Gold, which the rule
  refuses, and Ondo's stock tokens, whose compliance contract and burner role amount to the same power (off the list
  since 2026-11-21). A token whose balances move without a transfer is never a component: Backed's xStocks report
  shares times a multiplier one key sets, so the list holds each one's ERC-4626 wrapper, whose balances stay fixed and
  whose `convertToAssets` carries the multiplier (`design/2026-11-21-xstocks.md`, section 2);
  `testFork_everyWideTokenPassesTheCheck` pins Tether Gold as the one refused entry and GALA, whose blocklist sits
  beside a `burnFrom`, as the one for review (CF-4). SAND, whose two admins' operators move any holder's balance, and
  RLB, whose code is unverified, left the list on 2026-10-18 after the source reading
  (`design/2026-10-18-token-source-reading.md`), the owner's call; `testFork_CF4_sandGoesToReviewWithItsAdmin` still
  pins SAND as review. Pausable components such as WBTC, MANA, CHZ, SENT, FLUID, GALA, FET, SNX, PLUME and the wrapped
  xStocks (both layers, through Backed's pausing Safe; RX-55)
  must be labelled in the app, and so must every other issuer a component adds: BitGo for WBTC, Binance for BTCB and
  every Binance-Peg coin, Tether for Tether Gold, Backed for every wrapped xStock, Wormhole for every wrapped copy,
  and both Binance and Wormhole for a copy wrapped from a Binance-Peg coin.

## Conventions

- **Licenses.** Our own files carry `// SPDX-License-Identifier: BUSL-1.1` (`LICENSE`), except the interfaces of our
  own under `src/interfaces`, which carry `MIT` so integrators can build against them. A file copied from another project
  keeps its upstream header and license, names its source and commit, and is listed in `NOTICE`.
- `pragma solidity 0.8.28;` in `src/` and `script/`; tests use `^0.8.24`. The compiler is pinned to 0.8.28 in
  `foundry.toml`, and CI pins Foundry v1.8.1 and eth-wake 4.22.1 in `.github/workflows/test.yml`.
- **Paths start at the repository root** (`test/Repo.t.sol`), and a file in an agent's scratchpad is written
  `.../scratchpad/...`. Never write a path on your machine: a home folder names its user, a temporary folder belongs to
  one machine, and an agent's folder is named after its owner's home folder. CI fails on one
  (`Check no committed file names a local path`), and `test/Repo.t.sol` pins that step.

  A vendored struct may retype `Currency` and `IHooks` to `address`, which is ABI-identical. Change vendored code only
  to replace a dependency, never to restyle. Both router libraries record the input layout of every command and action
  they name, from `Dispatcher.sol` and `Actions.sol` at those commits, because that layout is what the zap encodes
  against.
- Custom errors, not revert strings. An error that more than one contract raises is declared once, in
  `src/interfaces/IXindexErrors.sol`, which the factory, hub and zap interfaces extend. Tests name it
  `IXindexErrors.<Error>.selector`, because Solidity does not resolve an inherited error through
  `IWeightedIndexFactory.<Error>`; for the same reason a test names `issue`, `redeem`, the previews, `componentTokens`,
  `rebalanceNonce` and `isIndex` through `IIndexHub` and `IIndexFactory`, which the weighted interfaces extend.
  Immutables in SCREAMING_SNAKE_CASE. Loop counters initialised explicitly (`uint256 i = 0`). Modifier logic lives in a
  private function (`test_A1a06_modifierLogicIsPrivate`).
- Foundry runs any test-contract function whose name starts with `table` as a table test: name none so, nor any
  function a test suite inherits.
- `foundry.toml` keeps `dynamic_test_linking = false`. With forge's default, a test function ends at the first
  `vm.expectRevert` followed by `new` of a `src/` contract, reported as a pass, and every check after it is skipped
  (LR-01). It also keeps `[invariant] fail_on_revert = true`: the handler only makes calls that must succeed, so a
  handler action that can legitimately revert has to check its precondition first (`canStartRebalance()`, a non-zero
  balance).
- **A regression test has to fail without its fix.** Check it against the old code or a mutant before relying on it.
  The logic review found tests that passed either way: mocked return values instead of the real flow, prices that never
  moved between two snapshots, a salt whose fields were never varied one at a time. The mutants worth rerunning on
  `WeightedHub` are listed under the settlement's rounding above; the arithmetic's are killed by the settlement
  vectors (`test/WeightedMath.vectors.t.sol`) and the rebalance's by `test/WeightedHub.states.t.sol`, each record
  listing its mutants. Every one of them is committed as exact edits in `test/mutants/mutants.json`, which CI's
  mutation gate runs (`test/mutants/run.py`): a fix to a finding adds its mutant there, with the suite that kills it,
  and a change to the code a mutant edits updates that mutant's edit in the same commit, since a stale edit fails the
  gate. Apply a mutant to a byte copy and restore the copy, never `git checkout` (the runner does both); grep a
  failing test as `\[FAIL.*\] (test_\w+)\(\)`, since a failure's message can print a bracketed number; and build
  once after.
- **Tests.**
  - One `*.t.sol` per contract; the hub's rebalancing, its rebalance state machine (`test/WeightedHub.states.t.sol`,
    the matrix of `design/2026-10-29-rebalance-state-machine.md`) and its invariants have their own files, and so do
    the invariants of `MintRequests`.
  - The settlement vectors live under `test/vectors/`: `settlement.py` is the exact model and the seeded generator,
    `settlement.json` its output, and `test/WeightedMath.vectors.t.sol` replays it through `vm.readFile` (the folder
    is in `fs_permissions`), never `ffi`. A change to `WeightedMath` regenerates the file in the same commit, and a
    change to the arithmetic's rules changes the model first, then reruns `proofs.py`, which checks the proof's
    chain on the model in exact rationals (`design/2026-11-10-oracle-free-rebalance.md`, section 3). `test/WeightedMath.halmos.t.sol` is a Halmos harness: its
    `check_` functions are symbolic and only Halmos runs them; forge runs them at the concrete points of its one
    `test_` function, which keeps the file at CI's 100% coverage.
  - Mocks go under `test/mocks/`. Mainnet constants live in `script/MainnetAddresses.sol`, re-exported with test-only
    ones by `test/fork/ForkAddresses.sol`.
  - New behaviour needs a unit test, and a new revert path needs a test hitting the exact error
    (`vm.expectRevert(abi.encodeWithSelector(...))`).
  - Listing in tests goes through `WeightedTest._list(token)` or, in the zap, `MintRequests` and security
    suites, `XindexTest._listWith(token)`: `proposeListing`, a
    `vm.warp` past `LISTING_DELAY`, then `executeListing`. A test's executor names its fill by the market the test
    knows: `WeightedTest._onWeights(index, prices)` is the fair fill, and `_warpToFirstFill` the second it clears. `XindexTest._createIndex` builds an index from explicit
    units with the weights shared equally.
  - Compute every argument before `vm.prank`: an external call in the arguments consumes the prank.
  - Measure gas with every touched account cooled first (`vm.cool`), so a call pays the cold reads a transaction of its
    own would.
  - `foundry.toml`'s `fs_permissions` lists, read-only, exactly the files and folders `test/Repo.t.sol` reads: add the
    path a new check needs, never the root, so no test, script or dependency reads `.env` or the broadcast records
    (A7-18, `test_A718_noCheatcodeReadsTheEnvFile`).
  - An invariant handler comes with deterministic walks (`test_XS16_handlerReachesEveryPath...`) that take every line
    and branch of the handler on their own, so CI's 100% coverage does not depend on the fuzz seed. Check a new path
    with `forge coverage --report lcov --match-test <walk>` alone; never pin the seed instead (XS-16).
  - CI's workflow and both Foundry configs are pinned whole by their hashes (A7-12,
    `test_A712_theCiConfigIsPinnedWhole`): a change to one updates its hash in `test/Repo.t.sol` in the same commit
    (the failing test prints it), after a review of the whole change; the step pins there still hold every gate.
- **Scripts.** They keep their logic in public functions that take explicit arguments, so tests can call them without
  environment variables: `DeployWeighted.deploy`, which deploys the factory (and through it the `WeightedHub`
  implementation), the zap and `MintRequests`; `ConfigureWeighted.propose`, `execute`, `safeCalldata` and `status`;
  and `CheckToken.check`, which reports on one token. Environment variables are process-global and tests run in
  parallel, so each variable name is set by exactly one test (see `test/Scripts.t.sol`). In tests, script broadcasts
  come from `DEFAULT_SENDER`.
- **Deployment rules.**
  - Deployments never use raw private keys: `--account` keystores or `--ledger`.
  - `OWNER` and `GUARDIAN` are required, on each chain. `GUARDIAN` is the guardian's Safe, which holds the role
    itself; the guardian rules below read it.
  - On a mainnet the guardian must be a Safe that needs at least `MIN_GUARDIAN_THRESHOLD` (2) signatures: a key, an
    EIP-7702 delegated account, any other contract and a Safe of one signature are refused (`GuardianMustBeASafe`,
    `GuardianThresholdTooLow`, CA-M4). A key has no signers to compare with the owner's, so it passed every other
    check. The figure is the audit record's reading of "the guardian's Safe", and the owner's to change.
  - On a mainnet the owner must be a contract that is not an EIP-7702 delegated account. A Safe owner must need at least
    `MIN_OWNER_THRESHOLD` (3) signatures, the design's 3-of-5 (the owner's call on 2026-09-30), and have no enabled
    module. Any other contract, such as a timelock, is refused unless the operator sets `OWNER_IS_NOT_A_SAFE` to that
    owner's address (A7-08): the script cannot tell who signs for it. An acknowledgment names its owner, so a stale one
    acknowledges no other, and none lowers a Safe rule.
  - When the owner is a Safe, neither the guardian nor the broadcasting key may be one of its signers (SA-06).
  - Neither role may be a market contract: the router and the PoolManager, and on a mainnet every token and mint
    currency in the address book (CR-I37).
  - On chains 1, 56 and 8453 the market addresses are that chain's address book's and nothing else (`MainnetOverride`);
    elsewhere they come from the environment. A pinned chain's own id decides its book: 56 is BNB Chain and 1 is
    Ethereum, whatever code stands at either router's address, because both routers are CREATE2 deployments anyone
    can replay onto the other chain (Ethereum's stands on BNB Chain). Under any other id, a chain-id override
    included, BNB Chain's router having code names BNB Chain and is asked before Ethereum's (RX-23). Never tell a
    real chain 1 or 56 by code alone (mutants N1, N2 and N5). Base is told by its id, 8453, and by nothing else:
    all three routers' addresses have code on the other two chains, so no router's code names Base, and BNB Chain's
    standing there read a deployment on Base as BNB Chain's until 2026-11-21 (mutants N6 and N7). A run against
    Base's state under another id stays pinned, to BNB Chain's book, and stops at its USDC address.
  - On chains 1, 56 and 8453 `deploy` broadcasts only the build `DeployWeighted`'s `FACTORY_INITCODE_HASH`, `ZAP_INITCODE_HASH`,
    `BUILDER_INITCODE_HASH` and `REQUESTS_INITCODE_HASH` record (`BuildNotReleased`, CF-5). A
    change to `src/`, a dependency or the compiler settings fails `test_CF5_theReleaseHashesAreThisBuilds` until those
    four are set to the values it prints, in the same commit. The test stops at the first mismatch; `cast keccak` of
    each artifact's `bytecode.object` gives all four. `foundry.toml` keeps `auto_detect_remappings = false`: the detected remappings
    carry the checkout's absolute path into the metadata, so the hashes differed between machines and CI. After
    changing `foundry.toml`, rebuild with `forge build --force`, since the cache can keep the old artifacts.
- **Mainnet addresses** are verified on-chain before being committed: tokens by symbol and decimals, and the router
  and the PoolManager by their runtime code hashes, since every Universal Router build answers `poolManager()` alike
  (CR-I35). `test/fork/MainnetAddresses.fork.t.sol` checks `script/MainnetAddresses.sol` that way and lists both lists
  on a fresh factory, and `test_CRL08_theListsAreTheReleaseRecord` pins every list's addresses
  against a table written independently of them. The WBTC
  address is `0x2260FAC5E5542a773Aa44fBCfeDf7C193bc2C599`; an earlier draft had a wrong one. A Wormhole copy of a
  Binance-Peg coin the app labels Custodial. `script/PythIds.sol` holds each coin's Pyth id for the keeper alone,
  which prices its own trades off chain; no contract or script reads it. BNB Chain's addresses are
  `script/BnbChainAddresses.sol`, checked the same way by `test/fork/BnbChainAddresses.fork.t.sol`, its list pinned by
  `test_CRL08_theBnbListIsTheReleaseRecord`.

## Product decisions already made (do not re-litigate silently)

**Coinbase's coins and stocks on Base** (the owner's calls of 2026-11-22: "add stocks on base also", then, told that
Base's stock tokens are Coinbase's and that Backed has deployed only four wrappers of older tokens there, "add all
coinbase wrapped tokens in base"; `design/2026-11-22-coinbase-on-base.md`). Read as every token Coinbase issues on
Base: the six Coinbase Wrapped coins and its ten stock tokens, all Custodial. It reverses, for Base, the refusal of
cbBTC of 2026-11-21, and brings DOGE back on Base as Coinbase's own cbDOGE. The feed rule of 2026-11-19 is not applied
to Coinbase's stocks: the owner named them. Said with it: Coinbase can block and pause all sixteen and upgrade the
five coins it issues there; no stock token is one share; the stocks' evidence is a simulation by Base's node, not a
local fork test; and Coinbase offers the stocks outside the United States only.

**A third deployment, on Base** (the owner's call of 2026-11-21: "we have to add base . users should be able create
indexes on bnb eth and base"; `design/2026-11-21-base-deployment.md`). It reverses "no Base deployment for now" of
2026-10-18. Asked whether "users create" reopens creation, the owner kept the gate: "it should be like this. we have
to approve and give them acces to out infrastructure and index creationg", so "Only the team creates indexes" below
stands on every chain, a partner being a wallet the owner approves. Asked what Base lists, the owner first chose the
coins issued there; told that only WETH, AERO and ZRO are, MORPHO and VIRTUAL being copies of Base's own bridge, the
owner chose to add those copies: each coin of Ethereum's list whose copy Base's standard bridge mints, proven on
chain by the Ethereum token and the bridge the copy names and by the backing the bridge holds on Ethereum, labelled
Bridged, thirteen that day. It bends "Wormhole is the one bridge accepted for wrapping" for Base alone, said to the
owner: Base's bridge is run by the keys that secure Base itself, so it adds little trust beyond using Base at all.
Said with it: Base has no stock, Backed having deployed no wrapper there; Uniswap, the zap's one venue, routes a few
of the sixteen, Aerodrome holding most of Base's depth; cbBTC, a custodian the lists do not have, is not listed; and
an index lives on one chain.

**Up to 200 coins in one index** (the owner's call of 2026-11-21). The owner asked for 1,000, then 500, then, told
why neither can work, for "as much as our contracts support". Measured that day: Ethereum caps a transaction at
16.78M gas, and BNB Chain and Base show the same cap in their blocks; at 500 coins creating an index costs 56M and
minting, redeeming and rebalancing 18.5M to 22M each, so such an index could be neither created nor left. Creation
passes the cap near 234, and the limit is 200, the most that leaves every path a sixth of a transaction to spare (the
design rule "Two hundred is what the contracts carry"). It replaces "up to 100 per index", unchanged since v1. What it
gives: one index can hold all of Ethereum's list, 171 coins, or all of BNB Chain's 116. What it costs, said to the
owner: the factory's release hash moves; a 200-coin index is minted in kind, through the builder in six buys, or
through `MintRequests`, never through the zap, which stops near 35; and a fill of that many legs fits a transaction
only for an executor that already holds the coins. 500 or 1,000 stays possible only as another design, with
creation, issue, redeem and the fill each spread over several transactions; not taken.

**Two deployments, each holding its chain's coins in kind** (the owner's call of 2026-11-13: "we are the ones who
create indexes now. lets also create bnb chain factory or whatever is neccesery so on both sides we will have in kind
tokens. we will have more little list on ETH but no problem"; `design/2026-11-13-bnb-chain-deployment.md`). Ethereum
and BNB Chain each get the same contracts under their own Safes; nothing crosses, and an index lives on one chain.
It came after the owner asked whether an Ethereum index could keep its collateral on another chain: it can only with
vaults of our own, which stay refused. It reverses the owner's refusal of a BNB Chain deployment on 2026-11-10 and,
in part, "One index on Ethereum" of 2026-10-10 below: no single index holds every listed coin any more. Said to the
owner with it: a buyer who wants both chains' coins buys two tokens; nine of BNB Chain's twelve coins are Binance's
custody, with Wormhole no party there; and Uniswap, still the zap's only venue, has a market for six of the twelve.
Decided the same day (the owner: "we have to delete bnb ones and that bnb ones should be on bnb chain that we built
today"): the six Wormhole copies wrapped from BNB Chain (XRP, ADA, LTC, DOT, ATOM, BNB) leave Ethereum's list, and
those coins are held on BNB Chain in kind; the nine copies from other chains stay on Ethereum, since neither chain has
an in-kind home for them (asked whether all fifteen should go, the owner kept them). Their addresses stay recorded in
`script/MainnetAddresses.sol` for a relisting, and the keeper's restock serves AVAX, OP and AERO by default. Not
decided: PancakeSwap as a venue on BNB Chain, which the call of 2026-10-14 below still refuses.

**USDC and USDT are the only currencies** (the owner's call of 2026-11-18: "lets leave payments with only stable coins
usdt and usdc"). Asked whether the contracts should enforce it or the app alone, the owner chose the contracts: the zap
and the basket builder take and pay the deployment's USDC and USDT and revert `NotAStable` on anything else, and no
entry point takes ether. It reverses the ether entry of 2026-10-29, and narrows the burn, which had paid out any token
the caller named. `MintRequests` already took the two alone. The app's ether paths follow when it moves to this build
(asked the same day, the owner kept this change to the contracts for now).

**Backed's wrapped xStocks in place of Ondo's stocks** (the owner's call of 2026-11-21: "we will use wrpped versions",
then "i think it will be better to use xstock 100 percent and delte ondo cause our team will contact them and we will
have nice collaborations"). Every US stock and ETF the list holds is Backed's ERC-4626 wrapper of an xStock, never the
xStock, whose balances move with a multiplier; the 17 Ondo stocks of 2026-10-10 left, and the call of 2026-11-19 to keep
Ondo and add xStocks only where it had none is reversed. Said to the owner before the build: no wrapper has a pool, so
those legs need a filler with stock, which the collaboration (an authorized participant at Backed) is meant to give;
one key of Backed's sets every multiplier and so every wrapped leg's value; a 2-of-3 Safe upgrades them all; and the
keeper did not value a wrapper until it read `convertToAssets`, which it does since the same day
(`design/2026-11-21-xstocks.md`, sections 5 and 8).

**OP's copy off the list** (the owner's call of 2026-11-21: "remove op for now"). The restock's end-to-end test
could not buy OP on Optimism that day: with OP near $0.07, Uniswap v3's deepest OP pool there held about $35,000 of
USDC, and $1,430 of OP cost 4.7% over the pools' price, past `ROUTE_MAX_LOSS_BPS` at every size the halving reached.
No Ethereum pool trades the copy, so an index holding it would rebalance it from an operator's stock alone. It left
`script/Listings.sol`, the keeper's catalogue and the restock's default coins; its address stays in
`MainnetAddresses` and its row in the restock's table, for a relisting once its pools deepen or the restock has
another venue there. AVAX's and AERO's copies, which the same test bought and bridged that day, stay, and SOL's.

**Five Wormhole copies off the list** (the owner's call of 2026-11-18: "for now, let's just remove" them, since the
team creates every index and tells partners what it holds). JUP, PYTH, SUI, APT and ALGO left `script/Listings.sol`:
no Ethereum pool trades their copies, so a rebalance buys them only from stock bridged in from Solana, Sui, Aptos or
Algorand, and that restock has never sent a transaction; the local chains cannot run their venues, so proving it
would take a live run with funded wallets. SOL's copy stays, which a Uniswap V3 pool against WETH trades at the
market (read that day: $74.63 a coin against OKX's $74.76, a $22k sale 0.5% worse than one coin), and so do AVAX,
OP and AERO, which the EVM restock serves. The addresses stay in `MainnetAddresses` and the signers in
`keeper/restock/`, for a relisting once a live run has proven them. Asked before it, the owner weighed a token that
tracks prices without holding the coins; it was not taken, since it needs a price feed and a counterparty to every
gain, the opposite of "No oracle" below.

**No oracle** (the owner's call of 2026-11-10: "we have to cut off oracles somehow and keep rebalance safely", then
"yes build oracle free rebalance"). No contract reads a price. An index still rebalances toward its fixed percentages,
through an auction in which the executor names the units and the index checks a gain in units against a falling bar
(`design/2026-11-10-oracle-free-rebalance.md`). The owner's reason: "there are too many hacks nowadays", and this
"will be really big step towards security". What it removes: three of Pyth's five keys could take a fifth of every
index per fill. What it costs, said to the owner before the build: a fair price now needs an honest executor bidding, ours first, where Pyth gave one whoever filled;
a lone executor keeps the index's distance from its weights (0.3 to 0.6% in an ordinary week), which was described
then as the rebalance's proceeds and never the holders' principal. That description was wrong, and was corrected the
same day: the distance comes out of the holders' value, and it is about 5% after one coin of two doubles (the design
rule above has the figures). It supersedes "Pyth is the only oracle" of 2026-10-05 and "leave
rebalance as it is" of 2026-11-10, both below, and with them the guardian relay of 2026-11-02, the Pyth plan, the
replay and the US-hours limits on stock legs. Dropping rebalancing for fixed amounts per token stays not taken.

**A quote with a start** (the owner's call of 2026-11-10, after reading how Reserve's Index DTFs rebalance: "lets add
it to our contracts"). The owner or guardian may post prices of their own with a start, and a fill of that proposal
must then also bring in at least `1 − tolerance` of what it takes out at those prices. It amends "No oracle" above in
one respect, said to the owner before the build: a price now enters a contract, from the owner or guardian and only to
refuse a fill; no feed, oracle or pool is read, and the index's safety still rests on units alone, since a fill must
pass both checks. What it buys: a lone executor keeps at most the tolerance of what it trades. What it does not: a
stranger's plain start carries no quote, and a quote goes stale over the six hours of a proposal. A hot key that
narrows prices before each auction, as Reserve's launcher does, was not taken.

**Only the team creates indexes** (the owner's calls of 2026-11-09 and 2026-11-10): the factory refuses `createIndex`
from any wallet its owner has not approved, and the site lists the team's indexes. The call was made twice. First on
2026-11-09 and 2026-11-10, because open creation was hard to manage and a risk to the name: a stranger's look-alike
index under our factory, served by our zap at the fee caps; a guardian and a keeper whose work grows with every index
anyone makes; and creation spam at a creation fee of zero. Reserve's way, an open contract behind a curated app, was
considered and refused once it was clear strangers could still create on chain. On the afternoon of 2026-11-10 the
owner reopened creation ("everyone can create an index on our website"), and the gate was removed. That evening a
fourth cost was put to the owner, found only after the oracle-free rebalance was built: with no price on chain, a
creator can make an index far from its weights and drain it through its own auctions, up to a fifth a fill. The
owner's answer: "that mean everyone creating index is bad. ok lets move to our old plan that only xindex team can
create and list indexes on our website". The gate is back, and reopening creation needs an answer to that cost first.
A partner asks the team: the site's create page is the wizard for approved wallets and a contact link for everyone
else. The team creates the index and hands the partner the creator role, with its fee (`transferCreator`,
`acceptCreator`). It changes nothing about funds, token issuers, Wormhole or the rebalance; it makes the team the
issuer and gatekeeper of every index, which counsel's reading must cover. It supersedes "no team index" of
2026-10-06, below. Dropping rebalancing for fixed amounts per token, discussed on 2026-11-10, was not taken.

**One index on Ethereum, the missing coins as Wormhole-wrapped legs** (the owner's decision of 2026-10-10,
`design/2026-10-10-one-index-wormhole-legs.md`): one deployment, on Ethereum; an index holds up to 100 coins of the top
300 in kind; a coin Ethereum lacks is listed as the copy Wormhole's token bridge wraps from its home chain, attested by
anyone, priced at the coin's Pyth feed, labelled Bridged (and Custodial from a Binance-Peg source). Wormhole is the one
bridge accepted for wrapping, because its token bridge is permissionless and its SOL copy was already listed. The
record's third reason, that its guardians sign Pyth's updates, no longer holds on chain: since 2026-08-26 Pyth on
Ethereum verifies with its own five keys, so wrapped legs add Wormhole as a party of its own. The BNB Chain deployment
it shelved was deleted on 2026-10-13 (the owner's call). Own vaults, own proofs and any other bridge stay refused. The
listing rules below (memecoins, exchange tokens, NIGHT, the WBT rule) are unchanged.

**No vaults** (the owner's decision of 2026-10-07): Stage B's vaults, proofs and verifiers are retired. Other chains'
coins come in only as tokens that exist on Ethereum and pass `CheckToken`; Binance-Peg sources are listable, labelled
Custodial. The same decision added a BNB Chain deployment, which the one-index decision shelved and the owner deleted on
2026-10-13. Not planned: a Solana deployment (a Rust rewrite for about 3% of coverage), L2 deployments (about 0.2% of
coverage; at most one later, for cheap minting). Tokenized stocks, once on this list, were admitted on 2026-10-10
(below).

**v5 replaces v4's market-cap index** (the owner's calls on 2026-10-05). Creators choose each coin's percentage; the
weights are fixed at creation; the index rebalances to them. Its oracle, Pyth, was removed on 2026-11-10 (above); what
follows in this paragraph is the call as it was made. Pyth is the only oracle: Chainlink alone,
and Chainlink as a second check on the coins it covers, were both refused. v5 is custom percentages only. Its
parameters (section 8 of the spec) wait on a replay of Pyth's history, and Hermes needs a paid API key, an operating
cost the owner weighs before launch.

**The listings** (the owner's calls on 2026-10-06):
- No team index at launch: creators make every index, so "flagship" names no product. Superseded on 2026-11-10: the
  team creates every index (above).
- The admission rule stays the WBT rule; Binance-Peg coins stay listable, labelled Custodial.
- The v5 Ethereum list is 27 coins: no OKB, BGB, GT or GRAM. NIGHT is refused. INJ, SHIB and PEPE joined on
  2026-10-10, from CoinGecko's top 100; SHIB and PEPE on the owner's call lifting the memecoin exclusion for those
  two. The same day SOL moved to Ethereum as Wormhole's copy and left BNB Chain's list (the owner's rule: a
  Binance-Peg coin with a listable Ethereum copy is held on Ethereum), making 31 on Ethereum and 16 on BNB Chain,
  whose list went with its deployment on 2026-10-13.
- **Real-world assets** (the owner's call on 2026-10-10): Tether Gold and Ondo's tokens for the 17 of
  CoinMarketCap's top-20 real-world assets that Ondo issues (Berkshire has none; silver has no listable token), making
  49 on Ethereum, labelled Custodial. The owner accepted three costs: the issuers can block and burn holders; most have
  no Uniswap liquidity, so they mint in kind or through `MintRequests` and a rebalance needs an executor that holds or
  mints them, against the 2026-10-06 rule that refused BGB and GT for want of a route; and six (TSM, AVGO, LLY, JPM,
  WMT, V) have only US-hours Pyth feeds, so an index holding one can settle a rebalance only while that market is
  open, or with the stock kept. The legal question of offering stocks is the owner's. The 17 Ondo stocks left on
  2026-11-21 for Backed's wrapped xStocks (below); Tether Gold stays.
- TRX was held as the BEP-20 TRX of TRON's closed BTTC bridge, on BNB Chain; with that deployment deleted it is not
  listed, and its Ethereum copy is not either.
- Bitcoin is held as WBTC (the owner's call on 2026-09-29; do not reopen it).
- DOGE is off the list for now (the owner's call on 2026-10-14). Its only listable form was Wormhole's copy of
  Binance-Peg DOGE, and Pyth prices DOGE, not the copy: a broken peg or bridge would leave the copy priced as DOGE.
  Binance-Peg DOGE is a proxy whose admin, one externally owned key on BNB Chain, can replace its code (read that
  day). The copy's address stays recorded in `script/MainnetAddresses.sol` for a relisting. XRP, whose Binance-Peg
  source answers `mint(uint256)` to one key but cannot change its code, stays listed.
- The owner's calls of 2026-10-18 on the source reading (`design/2026-10-18-token-source-reading.md`): SAND and RLB
  are off the list. SAND's two multisig admins and 22 operator contracts can move or burn any holder's balance with no
  timelock, which the WBT rule exists to stop even without a blacklist; RLB's implementation is unverified and one
  externally owned key can upgrade it. H, PLUME, SNX, SYRUP, GALA and MANA stay, their admins' powers named by the app;
  MANA, CHZ, SENT and FLUID are labelled Pausable. Wormhole's copies of BNB, SUI and SEI joined the list the same day.
- The twelve Ondo legs priced at their share's feed stay (the owner's call of 2026-10-18), under the procedure of
  `design/2026-10-18-pre-mainnet-readings.md`, section 2: the guardian keeps an affected leg around a corporate action,
  and a leg is relisted at its token's own feed once Pyth publishes one. The procedure also has the guardian cancel each
  auction of an index that cannot keep such a leg around a split (a two-leg index), the keeper's stock allowance for
  those legs stays at zero, and Ondo's terminations, paid only to KYC'd redeemers, are a loss for holders still in at
  the date, so the app tells them to exit first (RX-2, RX-7, RX-29). Moot since 2026-11-21, when the Ondo legs left
  the list; it applies again to any relisting.
- The owner's calls of 2026-10-19 on the red team (`audit/2026-10-18-red-team.md`): BTT and SEI's Wormhole copy are off
  the list (BTTC's bridge closed in June 2026; the copy of SEI redeems only through Sei's CosmWasm side, which Sei is
  shutting down; RX-28, RX-32), their addresses kept in `script/MainnetAddresses.sol` for a relisting; ZK is tiered
  Bridged, ZKsync's bridge copy (RX-19); the queue drops USX and CASH (stablecoins), BP (an exchange's token) and S
  (Wormhole does not serve Sonic), and holds FIL until its Binance-Peg source passes a reading (RX-11, RX-20, RX-35,
  RX-64). An index holding one of the six US-hours stocks first becomes fillable at the next open, near `MU_MIN`: the
  app says so at creation, and the keeper times its own starts for a session (RX-3); the hub is unchanged. Superseded on
  2026-10-26, the owner's call after an outside reviewer raised RX-3 again: the hub fixes it, a start reading every
  moving feed and the auction cut to 4 hours, so no auction can reach a reopening.
- ATOM stays listed, and the restock service does not serve it (the owner's call of 2026-10-20). Its Wormhole copy is
  minted only from Binance-Peg ATOM, which has almost no market on BNB Chain (read on 2026-10-19: selling $500 lost
  305 bps on PancakeSwap v3, $1,000 lost 22% on v2). Ethereum's other ATOM tokens are no way round it: Gravity Bridge's
  (`0x8D983cb9388EaC77af0474fA441C4815500Cb7BB`, 12,069 ATOM) and Axelar's axlATOM
  (`0x27292cf0016E5dF1d8b37306B2A98588aCbD6fCA`, 979 ATOM) are other bridges, which the Wormhole-only rule refuses,
  and neither has a Uniswap market (read on 2026-10-20). An index holding ATOM fills only from stock an operator adds;
  buying it on Binance, the exchange route the owner turned down on 2026-10-19, is the one automatic source left.

**Swap venues** (the owner's call on 2026-10-14): the zap swaps through Uniswap's Universal Router 2.0.0 alone, V3 or
V4 per leg, chosen by the caller. PancakeSwap's v3 Universal Router, a third venue per leg since 2026-10-06 (chiefly
for CAKE), and THORChain, an app-side rail added the same day (`design/2026-10-06-swap-venues.md`), were both removed on
2026-10-14: users come with USDC or USDT (from 2026-10-29 to 2026-11-18 also with ether, through the zap's
`mintWithEth` and `burnToEth`; fiat and other-chain entry stay app-side and undecided). CAKE stays listed; its legs route through Uniswap's pools, or it mints in
kind or through `MintRequests`.

**Fees, cadence and private indexes** (built 2026-10-14 on the research record's defaults): fees in shares with the
platform's policy at zero until the owner sets one, so the no-fee call of 2026-09-30 survives as a configuration; a
rebalance interval per index from 7 to 91 days; a private index is one the app does not list plus, if the creator
chose it, a mint allowlist the creator keeps. The owner's calls of 2026-10-18 on the record's section 9: the cadence
menu is {7, 14, 30, 91} days; private indexes are unlisted and mint-gated, both opt-in; Xindex runs the first filler;
the basket builder ships at launch; the replay decides the hardenings; the coin pages show the listed set and tiers;
no Base deployment for now (reversed on 2026-11-21, above); the creation fee is zero. The platform's fee, the referrer's share and the platform's
streaming rate are not decided yet; the legal reading is counsel's.

**Unchanged from earlier versions:** an owner Safe of at least three signatures; fixed constituents; no protocol bots
or hot keys; component whitelist only; the burner chooses the exit stablecoin, USDC or USDT, or exits in kind; the mint
currency is not tracked per holder.

If a change would alter any of these, say so explicitly.

## Not built (candidate backlog)

- `createAndMint`.
- Constituent changes (a new list is a new index).
- Mixed-venue legs (a single leg splitting across V3 and V4).
- Per-pair partial-fill auctions.
- A backstop for auctions too small to pay: the keeper in `keeper/` fills only what pays, unless its operator sets a
  subsidy (`MIN_PROFIT_USD` below zero).
- An aggregator or Universal Router 2.1 zap.
- V4 pools on Sepolia, so the V4 legs get a testnet rehearsal rather than only fork and mock coverage.
- A deployment on a second L2: Base is built since 2026-11-21, and no other is planned.
- Aerodrome as a venue on Base, where most of that chain's depth sits: the zap swaps through Uniswap alone.
