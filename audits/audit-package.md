# External audit package

The brief for the external auditors: what to audit, at which commit, how to build it, what the system promises, who is
trusted with what, where we want the most attention, and what every earlier review found. It describes the quoted
rebalance of 2026-12-09 (`audits/retired/quoted-rebalance.md`) with the owner's listing at once
(`audits/retired/listing-delay.md`), and replaces the package of the Pyth-check candidate
`532fff3`, which `git show 6e2a487:audits/audit-package.md` keeps; `audits/archive/audit-package-oracle-free.md`, which
described the oracle-free candidate (`e2508f7`, packaged at `7a1d9c2`), is kept as written too. It points to the
repository's own records rather than repeating them; `CLAUDE.md` is the full rule book, and every rule there that says
"must" or "never" is a property we expect the audit to try to break.

Every earlier review in this repository is internal, the work of agents and of the team. None is an external audit.

## 1. Commit

The candidate is the branch `feat/quoted-rebalance` at `a2bb0ab`, the last commit that changed `src/` or `keeper/src/`;
the branch's later commits change the scripts, the tests, the keeper bot and the documentation alone.
Read it against `532fff3`, the previous candidate, whose `src/` and `keeper/src/` `6e2a487` leaves unchanged:
`git diff 532fff3 -- src keeper/src script`. What it changes there:

| Change | What it changed | Record |
|---|---|---|
| `7d157a4`, the quoted rebalance | Only the factory's owner or guardian starts a rebalance, and every start posts their quote (`startRebalance(keepMask, prices, tolerance)`); the plain `startRebalance(keepMask)` is removed. No stranger clock: `restartAllowedAt`, `_permissionlessAt`, `_restartsEarly` and `_maskedFill` are gone, and every fill restarts `MIN_REBALANCE_INTERVAL` alone, the index's own interval holding its first start only (RW-3 closed). Pyth leaves `src/`: `src/PythPrices.sol`, `IPythPrices`, `IPythReader`, `IMultiplierToken`, `ISyntheticSharesOracle`, the factory's feeds, `WeightedMath.oracleCheck`, `oracleToleranceAt` and `MAX_ORACLE_TOLERANCE`, the hub's `_checkValues` and `BelowOracleValue`. No check of a creation's weights (`OffWeights`, `MAX_WEIGHT_DEVIATION`); changes of weights on every factory (`NoOracle` gone). `WeightedIndexFactory(owner, guardian, math)` and `new WeightedHub(math)`. In `keeper/src/`: `fill` is no longer payable and posts no Pyth update (`IPyth`, `WrongPythFee` and `NoOracle` gone) | `audits/retired/quoted-rebalance.md`, `docs/design/rebalance.md` (section 10), `docs/design/rebalance-state-machine.md` |
| `a2bb0ab`, the owner lists at once | `listToken(token)`, the owner's alone, lists a token in one call, reading and recording its decimals; `proposeListing`, `executeListing`, `cancelListing`, `LISTING_DELAY`, `listingEta`, `listingPending` and their events and errors are gone. `PROPOSAL_WINDOW` stays for guardian changes and changes of weights | `audits/retired/listing-delay.md` |

Before it, from `7a1d9c2`, the oracle-free candidate's `src/`, to `532fff3`, these commits changed `src/` or
`keeper/src/`; what the quoted rebalance removed of them is named above:

| Commit | What it changed | Record |
|---|---|---|
| `19eb583` | Pyth's check on every fill and a creation held to its weights at Pyth's prices (both removed since); weights the creator changes behind 7 days; `createAndIssue`, whose first issue the hub makes in its initializer; the owner's or guardian's start a week after any fill (RW-3); the mint pause; `WeightedMath` deployed on its own; RB-5 in the zap; HK-16 in `acceptCreator` | `docs/design/pyth-check.md` (retired), `docs/design/changeable-weights.md`, `audits/internal/attack-replay.md` |
| `737689f` | `keeper/src/` only: `KeeperExecutor.depositStock`, the treasury's deposit of an Ondo stock bought through UniswapX | `docs/design/uniswapx-restock.md` |
| `3a6a516` | The swap engine reaches each chain's own DEX beside Uniswap: PancakeSwap's Infinity Universal Router on BNB Chain, Aero's Metarouter on Base (`LocalVenue`, `localRoute`) | `docs/design/chain-venues.md` |
| `b747070` | The age of Pyth's prices a fill and a creation read (HK-25; removed since) | `audits/internal/attack-replay-ii.md` |
| `532fff3` | Feed kind `SharesOracle` (removed since). In `keeper/src/`: the executor reaches PancakeSwap's SmartRouter and Aero's CL SwapRouter (`LOCAL_ROUTER`, `LOCAL_KIND`, `LOCAL_ROUTE`) | `docs/design/ondo-svalue.md` (retired on chain), `docs/design/keeper-chain-venues.md` |

`src/MintRequests.sol`, `src/IndexZap.sol`, `src/BasketBuilder.sol` and the swap engine are unchanged by both, and so
are the zap's, the builder's and `MintRequests'` release hashes; the factory's and the math's move.

Solidity 0.8.28, EVM `cancun`, optimizer on at 100 runs, no via-IR (`foundry.toml`). CI pins Foundry v1.8.1 and
eth-wake 4.22.1 (`.github/workflows/test.yml`). The gates, on this candidate where they have run on it, and
otherwise as last run on the previous candidate `532fff3`:

| Gate | Last result |
|---|---|
| `forge fmt --check`, `forge build --sizes --deny warnings`, `forge lint -D notes`, for the repository and for `keeper/` | no findings, on this candidate |
| `forge test`, fork suites aside | 621 passing, none failing, on this candidate |
| `forge coverage` | on `532fff3`: 62 of 62 files at 100% of lines, statements, branches and functions |
| The mutation gate, `python3 -I test/mutants/run.py` | 379 of 379 mutants killed |
| `python3 -I test/vectors/proofs.py` | on `532fff3`: no failed check |
| Aderyn (`aderyn .`) and `wake detect all src` | on `532fff3`: no finding, no detection |
| Ethereum's five fork suites, near the head on a public node | on `532fff3`: `MainnetAddresses.fork` 10 of 10, `Security.fork` 11 of 11, `IndexZap.fork` 11 of 12, `WeightedHub.fork` 4 of 6, `CheckToken.fork` 8 of 10; none skipped. The five failures are not the code's: `testFork_mintWithUSDC`'s $100 sanity floor misses the basket's $86 at the head's prices, and the other four read state a public node no longer serves (HTTP 403). An archive node at the pins settles them. |
| BNB Chain's fork suite, near the head | on `532fff3`: 23 of 23 |
| Base's two fork suites, near the head | on `532fff3`: `BaseAddresses.fork` 16 of 17, its Pyth test written against the pin's price batch failing at the head; `BaseStocks.fork` 2 of 2, on Base's node (`eth_simulateV1`) |
| `forge test --root keeper`, with its two fork suites | 94 passing without an RPC, its three fork tests skipped, on this candidate; on `532fff3` the Ethereum fork suite 3 of 3, the chains' 3 of 3 on BNB Chain and on Base |
| `node --test keeper/test/unit/*.test.mjs`, and the request filler's harness | 262 passing, and 19, on this candidate |
| The keeper's end-to-end test (`keeper/test/e2e/run.mjs`), on a mainnet fork | not run on the candidate: it needs an archive node; its last run, on `914b262`, passed 45 of 45 |

The release hashes `script/DeployWeighted.s.sol` records for this build:

```
FACTORY_INITCODE_HASH  = 0x439eba5cca3623d8a8410f63f58d41071cc7a242bd3cbbe883b4323d640108cc
ZAP_INITCODE_HASH      = 0x60f9c309573c60e3f6eda263ba8d3fe2c2597de837299bb6210295d18ffcbdeb
BUILDER_INITCODE_HASH  = 0x9a8ce967c7c8c8cb1e491ebbef48035d4c1882507feaa2bf12de62abde00f753
MATH_INITCODE_HASH     = 0xfba6ba1a7a37ee96c7c07b45609e6fbb7de0f057e23caffda338dcec4af5c2f1
REQUESTS_INITCODE_HASH = 0x7d785e10a45709eb9ac85a6ffe06e18464bd0e5a5467d41ce10790aa8c800ce3
```

They are the build's, not yet the release: the frozen commit is the one they are fixed at after this audit (CF-5). On
chains 1, 56 and 8453 the deploy script broadcasts no other build (`BuildNotReleased`), and
`test_CF5_theReleaseHashesAreThisBuilds` (`test/Scripts.t.sol`) fails on any change to `src/`, a dependency or the
compiler settings, a comment included, until the five are set again. What can still change `src/` before the freeze
is any fix this audit asks for.

Findings against the candidate carry over: we re-read each against the frozen commit.

## 2. Scope

### Primary: the contracts that hold, move or value users' funds

nSLOC counts non-blank lines outside comments.

| File | nSLOC | Holds, moves or decides |
|---|---:|---|
| `src/WeightedHub.sol` | 629 | Each index: an ERC-20 clone that holds its components in kind; issue, redeem, `redeemSkipping`, claims whole or in part, fees in shares, the streaming fee's unit scale, the roles' start with its quote, the rebalance's notice and auction, the settlement at the units its executor names, the quote's check, the first issue in `initialize` (`FirstIssue`), `setWeights` for the factory alone, the clock (`_earliestRebalance`) |
| `src/WeightedIndexFactory.sol` | 456 | The owner's listings, at once, the wallets approved to create, creation by CREATE2 clone with the duplicate check in transient storage (`_seen`, `_unsee`), `createAndIssue`, changes of weights (`proposeWeights`, `cancelWeights`, `executeWeights`), the mint pause, the guardian's timelocked change, the fee policy, the creator role, gates and allowlists. It deploys the hub's implementation and takes `WeightedMath` as a constructor argument |
| `src/WeightedMath.sol` | 125 | Stateless, called by STATICCALL: the unit caps, the gain `Σ w · L(x)`, the bar, the amounts, the quote's check (`quoteCheck`) |
| `src/IndexZap.sol` | 173 | Stateless: mints from and burns to USDC or USDT, and nothing else, through the swap engine; permits |
| `src/UniversalRouterSwaps.sol` | 365 | The swap engine the zap and the builder share: Uniswap's Universal Router (V3 and V4) and the chain's own DEX, every command built in-house, pre-funding and a sweep or the Metarouter's closure |
| `src/BasketBuilder.sol` | 218 | Stateful: per-user escrows for baskets too wide for one transaction (buy over several calls, then issue; redeem, then sell) |
| `src/MintRequests.sol` | 183 | Escrowed limit orders (stablecoin for shares, shares for stablecoin) that anyone fills before a deadline. Unchanged since `7a1d9c2` |
| `src/libraries/*.sol` | 62 | Path packing, V4 types, Uniswap's and PancakeSwap's command bytes (`UniversalRouterCommands`), Aero's (`AeroCommands`) |
| `src/interfaces/*.sol` | 617 | Declarations, all our own, those of the parties we call among them: `IAeroMetarouter`, `IAeroCLFactory`, `IAeroPoolFactory` (Aero), `IUniversalRouter` |

2,211 nSLOC of implementation, 2,828 with the interfaces. New since `7a1d9c2`: `src/libraries/AeroCommands.sol` and
three interfaces (`IAeroMetarouter`, `IAeroCLFactory`, `IAeroPoolFactory`); `src/PythPrices.sol` and its four
interfaces came and went in between. Dependencies, pinned as submodules
and in `foundry.lock`: OpenZeppelin Contracts v5.7.0 (`cab19933c3`: `Ownable2Step`, `Clones`, `SafeERC20`,
`ReentrancyGuard`, `Math`, `SafeCast`, `Address`, `IERC4626`) and OpenZeppelin Contracts Upgradeable v5.7.0
(`14f52c54d3`: `Initializable`, `ERC20Upgradeable`, `ERC20PermitUpgradeable`). No proxy is upgradeable: indexes are
minimal clones of one implementation. No contract reads a price: the one price a contract takes is the quote the owner
or guardian posts with a start, which only refuses. No contract of the protocol is payable but the factory's two
creation entry points, for the creation fee.

Deployed sizes (`forge build --sizes`), to be read again at commit for the three that changed: `WeightedHub`,
`WeightedIndexFactory` (and its init code, which carries the hub's) and `WeightedMath`. Unchanged since `532fff3`:
`BasketBuilder` 21,018 bytes, `IndexZap` 19,042, `MintRequests` 5,889.

### Secondary: what makes a deployment correct

| File | Why |
|---|---|
| `script/DeployWeighted.s.sol`, `script/DeployChecks.sol` | Deploy the math, then the factory, the zap, the builder and `MintRequests`. Refuse a weak owner (a Safe below 3 signatures, with a module, an EIP-7702 account), a guardian that is not a Safe of at least 2 (CA-M4), overlapping roles, a market contract as a role, any market address but the chain's own book on chains 1, 56 and 8453, the chain's DEX (`pinnedLocalVenue`) included, and any build but the released one; `checkDeployment` compares each |
| `script/MainnetAddresses.sol`, `script/BnbChainAddresses.sol`, `script/BaseAddresses.sol`, `script/Listings.sol` | The three address books and the lists: 414 on Ethereum (61 coins and Ondo's 353 stocks and ETFs), 366 on BNB Chain (13 coins and the same 353), 500 on Base (22 coins and the 478 stocks Base's asset list names). `test_CRL08_theListsAreTheReleaseRecord`, `test_CRL08_theBnbListIsTheReleaseRecord` and `test_CRL08_theBaseListIsTheReleaseRecord` pin them against tables written independently |
| `script/ConfigureWeighted.s.sol`, `script/ScriptLists.sol`, `script/ScriptUtils.sol` | List the tokens through the owner's Safe. A listing is a token and its decimals; no feed is proposed, since `script/PriceFeeds.sol` is gone |

### Optional: the keeper's executor

`keeper/src/KeeperExecutor.sol` (634 nSLOC) and its interfaces (`IV3SwapRouter`, `IAeroSwapRouter`, `ITokenBridge`) are
the executor the reference keeper uses. It holds no protocol role and only its operator's funds: a USDC float, a stock
of coins without a route, and a stock of index shares. An attacker who breaks it takes the operator's money, not
holders'. Its bounds are the allowances its owner sets (stock per coin and per index, the float a request fill may
spend, restock per coin), and the consolidated audit found the one place a stated bound did not hold (`CA-H1`, fixed).
Since `7a1d9c2`: `fill` takes one `AuctionFill` and is not payable (it posted Pyth's update from `19eb583` until the
quoted rebalance); `depositStock`, the treasury's deposit, credited within the restock allowance as a bridged arrival
is; and the chain's own DEX (`LOCAL_ROUTER`, `LOCAL_KIND`, a route behind the byte `LOCAL_ROUTE`), approved for one
purchase's bound and set back to zero after it. Worth a read if time allows: `fill`, `fillMint`, `fillRedeem`,
`fillBatch`, `redeemBridged`, `depositStock`, `bridgeOut` and `_venueOf`.

### Out of scope

The keeper bot, restock service and invariant checker (`keeper/*.mjs`, Node), `script/CheckToken.s.sol` (a read-only
report), `script/PythIds.sol` (the keeper's catalogue, which no contract reads), `script/testnet/`, tests and mocks,
the web app (its own repository), the tooling the owner and guardian use to price a quote, and the third-party
contracts the system calls (Uniswap's, PancakeSwap's and Aero's routers and pools, the tokens), except where they meet
ours.

## 3. Build and run

In a clone made with `git clone --recurse-submodules`:

```bash
git checkout a2bb0ab   # or the branch's head, whose src/ and keeper/src/ are the same
forge build --sizes --deny warnings
forge lint -D notes
forge test --no-match-path 'test/fork/*'   # unit, fuzz and invariant tests, no RPC
forge coverage                             # 100% on every file is the gate
python3 -I test/mutants/run.py             # the mutation gate
python3 -I test/vectors/proofs.py          # the proof's chain behind the arithmetic, in exact rationals
forge test --root keeper                   # the executor's suite
node --test keeper/test/unit/*.test.mjs    # the keeper bot's unit suites
```

The fork suites run when their variable is set and skip otherwise. With `MAINNET_RPC_URL`, `BNB_RPC_URL` and
`BASE_RPC_URL` set to archive nodes, `forge test --match-path 'test/fork/*'` lists eight suites: Ethereum's five
(`IndexZap.fork`, `WeightedHub.fork`, `CheckToken.fork`, `MainnetAddresses.fork`, `Security.fork`), BNB Chain's
`BnbChainAddresses.fork`, and Base's `BaseAddresses.fork` and `BaseStocks.fork`, the last of which needs a node that
serves `eth_simulateV1`, since Coinbase's stock tokens are precompiles of Base that the pinned Foundry cannot execute.
`WeightedHub.fork.t.sol` is slow on a cold archive node, nearly all of it admission quotes; a public endpoint prunes the
state before it ends. `forge` loads `.env`, so a `MAINNET_RPC_URL` there runs the fork suites with `forge test`.
`docs/development.md` and `CLAUDE.md`'s "Commands" have the rest.

## 4. The system in one page

Three deployments share nothing: Ethereum, BNB Chain and Base, each under its own owner Safe and guardian's Safe, each
holding its own chain's tokens in kind. An index lives on one chain.

- **Creation.** A wallet the factory's owner approved calls `createIndex` with two to two hundred listed coins, each
  with its units per share and its weight, plus its fee rates and rebalance interval (7 to 91 days). No contract
  compares the units with the weights, which would need a price: the team creates on the weights at the app's prices.
  It clones the hub at a CREATE2 address whose salt commits to all of it.
  `createAndIssue` does the same and has the new index issue its first shares inside its initializer, the basket
  pulled from the creator, who approved the predicted address first (`predictIndexAddress`).
- **Issue** takes each component's backing for the shares (rounded up) and mints them; **redeem** burns shares and pays
  each component's backing (rounded down). Neither reads a price. `redeemSkipping` leaves named components in the
  index as claims booked to the recipient, so a frozen token cannot trap the rest; a claim is collected whole or in
  part.
- **Fees** are shares, never components: a mint and a burn fee to the creator, the platform and a referrer, and a
  yearly streaming fee charged by lowering a unit scale every share's units carry.
- **Rebalancing.** Only the factory's owner or guardian starts one, `startRebalance(keepMask, prices, tolerance)`, and
  every start posts their quote: a price per moving component, fixed for that proposal, and a tolerance under 100%.
  The first start waits out the index's interval from its creation, every later one `MIN_REBALANCE_INTERVAL`, a week,
  from the last fill. After a 2-hour notice a 4-hour auction runs. An executor, anyone, names every component's new
  units (`executeRebalance(newUnits, data)`). The index accepts them when two checks pass, in this order. The units':
  each leg stays inside its caps (at least four fifths of its own units, at most twice) and
  `⌊Σ w_i · L(x_i) / 10,000⌋` is at or above the bar, which starts at a half and halves every twelve minutes, with
  `L(x) = x − x²/2 + x³/3 − 3x⁴/10` at most `ln(1 + x)` on the capped range. The quote's: at the quote's prices the
  fill brings in at least what it takes out less the tolerance (`quoteCheck`, `BelowQuote`); a leg whose units do not
  change counts for nothing. The index then calls the executor back with what it sends out and what it must receive,
  and checks the backing invariant after.
- **Prices.** No contract reads one. The quote's prices are the owner's or guardian's, fixed at the start; whoever
  prices one reads an Ondo stock at its share's price times its sValue and a Coinbase stock token at its share's price
  times `multiplier()`, since no contract does.
- **Weights.** The creator may propose new weights for the coins the index holds, never a new coin, each at least one
  basis point. Anyone applies them from 7 days after the proposal to 7 days after that; the creator, the owner or the
  guardian cancels one; none applies during a live rebalance. The units follow at the next rebalance, under the two
  checks above.
- **The clock.** Nobody but the owner and the guardian starts. They wait out the index's interval before its first
  fill and a week after every fill, with a keep mask or without; after a cancel or an expiry they may start again at
  once.
- **The mint pause.** The owner or guardian stops new issues on one index or all (`pauseMinting`); the owner alone
  resumes them. Only an issue reads it.
- The **zap**, the **basket builder** and **`MintRequests`** sit outside the hub and use only issue and redeem. The zap
  and the builder take and pay the deployment's USDC and USDT alone, and swap through Uniswap's Universal Router 2.0.0
  and, on BNB Chain and Base, through the chain's own DEX, each leg naming one venue.

`ARCHITECTURE.md` (its section 3, the quote at 3.9), `docs/design/rebalance.md` (the units' rule and its proof, the
quote at section 10) and `docs/design/rebalance-state-machine.md` (six states, every transition) say more.

## 5. Roles and trust

| Party | Can | Cannot |
|---|---|---|
| Owner (a Safe of at least 3 signatures, 3-of-5 by design) | List tokens, at once, and propose guardian changes (7 days); delist; approve the wallets that create indexes; set the fee policy for later indexes; start a rebalance, posting its quote, with a keep mask or without; cancel a rebalance or a pending change of weights; pause and resume minting; transfer ownership in two steps | Touch any index's funds, units, coins or rates; make a quote accept a fill the bar refuses; propose an index's weights; pause an exit; upgrade; sweep |
| Guardian (a Safe of at least 2 signatures, holding the role itself) | Start a rebalance, posting its quote, with a keep mask or without; cancel a rebalance or a pending change of weights; delist; pause minting; cancel a guardian change that would remove the role | Move funds; make a quote accept a fill the bar refuses; resume minting; list tokens or propose weights; block its own replacement |
| Approved creator | Create an index of listed coins, naming units, weights, rates and interval within the caps; buy its first shares in the same call (`createAndIssue`) | Start a rebalance; anything on an index that exists; the approval is read at creation alone |
| Creator of an index | Propose new weights for its coins, behind 7 days and cancellable; gate minting and open it for good; hand the role on in two steps, which cancels its pending weights (HK-16); earn its fees | Start a rebalance; change components or rates, add a coin, set a weight of zero, or touch anyone's shares |
| Executor (anyone) | Fill an auction at units of its own naming that clear the caps, the bar and the start's quote; choose the block | Start an auction; take beyond the tolerance of what it trades at the quote's prices, which are fixed at the start, so the tolerance plus the market's move since (CA-M5); where the quote is wrong, beyond the units' bound: the index's distance from its weights at the market's prices |
| Ondo, as issuer | Block and burn a holder's tokens (its compliance contract and burner role), pause them (its pause manager, RX-55), upgrade every one of a chain's tokens through that chain's beacon, and change the shares a token tracks (`sValue`, CF-3): the whole value of those legs (353 of Ethereum's 414 listings, 353 of BNB Chain's 366) | Reach any other leg |
| Coinbase | Mint, pause and block an address on each of its 484 tokens on Base, upgrade the five coins it issues there (one account each), move a stock token's balance a policy does not exempt, and set each stock's multiplier, which values the leg and which whoever prices a quote reads | Reach any other leg |
| Base's bridge, and the keys that upgrade Base | Mint a copy, burn it out of any holder's balance, or upgrade either half of the bridge: the whole value of that leg (13 of Base's 500 listings, and cbETH) | Reach any other leg, or anything on Ethereum or BNB Chain |
| Wormhole's guardians (13 of 19) | Mint a wrapped copy's token or upgrade its bridge: the whole value of that leg (SOL's and AVAX's copies on Ethereum) | Reach any other leg |
| Other token issuers and bridges | Pause, blacklist, and for some burn a holder's balance or mint without a bound: Binance for nine of BNB Chain's thirteen coins, BitGo for WBTC, Tether for Tether Gold, PancakeSwap's MasterChef for CAKE on BNB Chain, the bridges and minters of Ethereum's other tokens of tier `Bridged` (`Listings.tier`; ICP's copy is minted by one key, `script/MainnetAddresses.sol`), each labelled in the app | Reach other legs: `redeemSkipping` leaves the frozen one behind, and a free-minted leg draws at most a bounded share of the rest per fill |
| The chain's DEX operators: PancakeSwap's Safe (3 of 7) and its V3 factory's owner on BNB Chain; Aero's Safe (3) on Base | Pause PancakeSwap's Infinity Universal Router; set the farm contracts PancakeSwap's V3 pools call on every swap; set Aero's fee and MEV-tax modules and pause its basic pools: make that venue's legs revert or cost more, within the caller's limits | Take a leg's pre-fund, which the router returns in the same call, or reach an index |
| Circle and Tether | Freeze or pause USDC and USDT, and Tether destroy a blacklisted balance, `MintRequests`' and the builder's included (`docs/known-limitations.md`) | Reach a component of an index |
| The keeper's keys (its hot key, the restock's treasury key, the executor's owner) | Spend the operator's float and stock within the allowances the executor's owner sets | Anything in the protocol: there is no keeper or bot role |

There is no keeper or bot role, no pause of an exit, no upgrade, no sweep and no renounce. `CLAUDE.md` ("No admin
power over funds, no rebalancing key") and `docs/decisions.md`'s Governance row record why each power is where it is.
`audits/internal/attack-replay.md`, section 3 (HK-4), shows what every role's key takes together.

## 6. Properties we expect to hold

Each has tests named in `CLAUDE.md`; we want each tried.

1. **Backing.** For every component `i`: `balanceOf(index) >= floor(totalSupply · units_i · scale / 1e36) +
   totalClaims[i]`, after every call, every interleaving, and every rounding (issue up, redeem down, a leaving leg's
   amount down, an arriving leg's up). The one way under it is an issuer destroying the index's balance; issue then
   refuses that index (RX-8).
2. **Holders can always leave.** `redeem` and `redeemSkipping` work in every rebalance state, with any subset of
   components frozen and with minting paused (`test_aPauseStopsIssuesAndNoExitNorARebalance`, and the holders' column of
   every row of `test/WeightedHub.states.t.sol`); no price is read, so none can stop one. Claims are payable once
   transfers resume. No speed limit, no cap on a burn.
3. **No contract reads a price, and the quote can only refuse.** No file in `src/` or `abi/` names a common price source
   or Pyth (`test_A713_noContractReadsAPrice`, `test_noContractNamesPyth`). The one price a contract takes is the quote
   the owner or guardian posts with a start. A fill passes the units' check before the quote's, and no quote passes a
   fill the bar refuses (`test_aQuoteOnlyRefusesWhatTheBarWouldAccept`); a wrong one stops its own proposal and nothing
   else (`test_aWrongQuoteStopsItsProposalAndNothingElse`).
4. **What a fill can take.** On units, an accepted fill never lowers the weighted product of the units: `L(x) ≤ ln(1 +
   x)` on `[−0.2, 1]`, every rounding goes against the executor, and the caps count units, never value. So at any prices
   the index is worth at least `e^(bar − D)` times what it was, `D` its distance from its weights at those prices (the
   spec's section 3 and Theorem 2). Under the quote it also brings in, at the quote's prices, at least what it takes out
   less the tolerance, the floor rounded up (`quoteCheck`).
5. **A quote ends with its proposal.** No quote accepts a fill the bar refuses, replaces the bar, outlives its proposal,
   or reaches an issue, a redeem or a claim (`test_aQuoteEndsWithItsProposal`, `test_aSecondQuoteReplacesTheFirst`).
6. **Only the owner or guardian starts a rebalance**, and every start posts its quote
   (`test_R16_onlyTheOwnerOrGuardianStarts`, `test_onlyTheOwnerOrGuardianPostsAQuote`). Only approved wallets create an
   index, and no contract compares a creation's units with its weights.
7. **The first issue pulls from its creator alone.** It is the one time the hub pulls from an account other than its
   caller: `FirstIssue.from` is the factory's `msg.sender`, only the factory calls `initialize`, once per clone, under
   the reentrancy guard, and the first issue runs every check an issue runs, a failed one reverting the creation
   (`test_theFirstIssuePullsFromItsCreatorAlone`, mutants FB1 to FB7).
8. **Weights change only behind their notice, and coins never.** Only the creator proposes; nothing applies before
   `WEIGHTS_DELAY` or after `PROPOSAL_WINDOW` past it, or during a live rebalance (`RebalancePending`); only the factory
   writes the hub's weights (`NotFactory`); no weight is zero; a handover cancels a pending change (HK-16). Nothing
   moves at the change.
9. **The clock.** The first start waits out the index's interval from its creation; every later one waits
   `MIN_REBALANCE_INTERVAL` after the last fill, with a keep mask or without, under any quote (XS-3, RW-3;
   `test_aFillStartsOnlyTheMinimumInterval`, `test_RW3_aSliverUnderAQuoteHoldsTheRolesOffAWeekNotAQuarter`,
   `test_theRebalanceIntervalIsTheIndexs`). After a cancel or an expiry the roles may start again at once. The rebalance
   is in exactly one of six states, and every action from each does what the matrix says
   (`docs/design/rebalance-state-machine.md`, `test/WeightedHub.states.t.sol`).
10. **The pause stops issues alone.** No redeem, `redeemSkipping`, claim, transfer, accrual or rebalance reads it.
11. **Executors are untrusted.** Tokens and the callback go only to `msg.sender`; every mutating entry point shares the
    reentrancy guard; state is written before any rebalance transfer.
12. **No power over funds.** No role moves a component except through issue, redeem, claims and settlements. The
    approval to create gates creation alone. A quote reaches only its own proposal, and can only refuse a fill.
13. **The zap and the builder take nothing, on every venue.** Every amount is measured as a balance change inside the
    call, at one address; a caller's calldata never reaches a router; no router ever holds an approval from either
    (`test_HK21_noRouterEverHoldsAnApproval`); a route names tokens, never pools, so no caller points the engine at a
    pool the DEX did not make (`test_HK22_aRouteCannotNameAPoolTheDexDidNotMake`); a leg's limit binds, the pass-through
    leg's included; no currency but the two stablecoins is taken or paid; no router of either venue is a valid
    recipient.
14. **`MintRequests` holds exactly its open escrows** (plus donations), `totalEscrow` is exactly their sum, under any
    interleaving with USDT's fee switch; a request fills only at the basket it was made on; nothing is taken into a
    token the contract holds less of than it owes. The builder's escrows hold the same.
15. **The salt commits to every term at creation**, the weights included, so no two configurations share an address and
    no relisting reaches an existing index's terms. After a change of weights the address still names the creation's.
16. **The scale only shrinks**, no settlement folds it into the units, and every accrual restarts the clock.
17. **The hub takes no ether** (`test_noRebalanceEntryPointTakesEther`); a creation's fee, the only ether in the
    protocol, is checked against the call's value and forwarded whole (HK-14).

## 7. Where we want the most attention

In order:

1. **The roles' start and its quote** (`startRebalance(keepMask, prices, tolerance)`, `_quotePrices`,
   `rebalanceQuote()`, `WeightedMath.quoteCheck`), new in this candidate. No reviewer outside the team has read it in
   this form. We want tried:
   - the order of a start's checks (the caller, the quote's length and tolerance, the interval, the proposal, the mask,
     each moving component's price), and which error each caller sees;
   - prices up to 2^128 − 1 and their sums in `quoteCheck`, a kept leg's entry recorded as zero, and the floor's
     rounding;
   - a quote that refuses every trade worth making and the sliver fill it still lets through, which now holds the
     index for `MIN_REBALANCE_INTERVAL` alone (RW-3);
   - an expired proposal, which keeps its quote until the next start writes over it, and a cancel, which leaves the
     quote's words in storage while `rebalanceQuote()` reports nothing;
   - whether any path lets a quote accept a fill the bar refuses, outlive its proposal, or reach an issue, a redeem or
     a claim; and the bound counted at the quote's prices, fixed at the start, against a market that moves during the
     six hours of notice and auction (CA-M5);
   - the interplay with a keep mask, both of which apply to the same fill.
2. **The clock without strangers** (`_earliestRebalance`, `canStartRebalance`): the index's interval before its first
   fill and `MIN_REBALANCE_INTERVAL` after every one, the roles' restart in the second a cancel or an expiry leaves, and
   the six states of `docs/design/rebalance-state-machine.md`.
3. **Creation**: the duplicate check in transient storage keyed by each token's address (`_seen`, `_unsee`, the
   contracts' only inline assembly, HK-2), and `createAndIssue`: the pull from `FirstIssue.from` inside `initialize`, an
   approval given to an address before it exists (`predictIndexAddress`), a component that calls back during the first
   issue (mutant FB3), and the creation fee's transfer after it.
4. **Changeable weights** (`proposeWeights`, `cancelWeights`, `executeWeights`, `WeightedHub.setWeights`): a change
   against a proposal started just before or just after it, the window's edges, the handover (HK-16), and what a creator
   who proposes a sharp change can gain, which the record bounds by the quote, the creator starting nothing
   (`docs/design/changeable-weights.md`).
5. **The roles and the pause**: a hostile guardian's weekly slivers (`docs/known-limitations.md`, "The guardian can
   stall rebalancing"), an index whose owner and guardian start nothing, and `pauseMinting` reaching an issue and
   nothing else, `feeTerms` being the one place it is read.
6. **The engine's local venues** (`src/UniversalRouterSwaps.sol` since `3a6a516`): `_checkRoute` and `_checkLocalRoute`
   (a family byte, then a path of V3's shape whose three bytes are a fee tier, a tick spacing, or zero and one),
   PancakeSwap's V3 and V2 commands on its Infinity Universal Router (an exact input of zero means "already paid"
   there), Aero's Metarouter with its pools looked up in the three pinned factories (`_aeroPool`, `_forwardAeroPools`)
   and its closure, which returns the whole balance of every token a batch touched, each sale one hop at a time, the
   stray and the unsold input told apart (RW-9), `SharedBalance` (RW-10), and the chain's router refused as a recipient.
   `InvalidLocalVenue` and the deploy checks fix one DEX per deployment.
7. **The gain's arithmetic** (`WeightedMath`): that `L` never exceeds the logarithm on the capped range (the margin at
   `x = −0.2` is three millionths), each rounding's direction, the caps at their edges, the bar's schedule and its
   rounding, units at the `uint96` edge, and `quoteCheck`. An exact model written from the spec generates 455 settlement
   vectors and 77 quote vectors that the contract replays word for word (`test/vectors/settlement.json`), and
   `test/vectors/proofs.py` checks the proof's chain in exact rationals. Nothing has proven the contract itself: a
   Halmos harness exists (`test/WeightedMath.halmos.t.sol`) and no run of it is part of the gates; Certora was not run.
8. **What a fill can take.** The claims are Theorem 2 on units, and the tolerance under the quote, counted at the
   quote's prices fixed at the start (CA-M5). We want them attacked: a sequence of fills across intervals, a fill
   against a pending issue or redeem, a fill behind a keep mask, a holder of the whole supply (a known limitation above
   one share, closed below it, RW-1), and every role's key together (HK-4: a fifth of a leg a week, after a week's
   notice, with the guardian silent).
9. **The settlement in the hub**: `_backing` as the one place shares and units become an amount, the post-check with the
   whole of `amountsIn` on top of what the index held, the executor's callback, the probes that a leg a fill grows or an
   issue pulls can leave again (RX-12, RW-8), the partial claim (CA-S01), and what holders are owed after an issuer's
   burn (first come, first served, CA-M3).
10. **Fees and the scale**: the mint and burn fee shares, recipient replacement (a recipient that cannot hold shares is
    swapped so none can block a mint or an exit), the referrer under a gate (AU-1), the streaming accrual's clock (XS-1,
    HK-24), the scale never folded into units (XS-2), and the creator's handover (RW-6).
11. **The zap on Uniswap, the escrows and the factory's lifecycle**: command construction, the sweep, V4 routes that
    revisit `tokenIn`, permits; `BasketBuilder` and `MintRequests` across every call, `totalEscrow` and `Underbacked`
    (CA-H2), the nonce a request binds (CA-M1) and the hash a fill binds (RW-7); listing at once and
    delisting, the guardian change, the approval to create, clone initialization, CREATE2 salt collisions.
12. **The tokens the lists hold**: Ondo's beacon proxies, whose transfers pass a compliance check and can be paused,
    USDT's fee switch, tokens that refuse or charge a transfer to oneself, a ledger two addresses write, and CAKE on BNB
    Chain, whose supply PancakeSwap's MasterChef mints.
13. **Gas at `MAX_COMPONENTS`, 200**, under EIP-7825's 2^24 cap, as `CLAUDE.md` records it on mock tokens
    (`test_theMostComponentsFitOneTransaction`, `test_aCreationWithItsFirstIssueFitsOneTransaction`): `createIndex`
    about 13.3M, a fill under a quote 8.8M with an executor that holds the tokens, `redeemSkipping` with every component
    skipped 10.2M, `issue` 8.9M, `redeem` 7.5M; `createAndIssue` about 110,000 gas a component, 13.4M at 125 and past
    the cap at 200. These figures were measured before the quoted rebalance and are to be read again at commit. We want
    the margin tried: a token that transfers dearer, a repricing of gas (EIP-8037's state gas, live on Sepolia), and
    whether any holder of a 200-coin index can be left without an exit that fits a transaction.

## 8. Accepted risks and known limitations

`docs/known-limitations.md` is the list, each entry with its bound. In short:

- **A lone executor keeps a margin.** Under the quote it keeps at most the tolerance of what it trades, counted at the
  quote's prices, which are fixed at the start, so the tolerance plus the market's move since (CA-M5). Where the quote
  is wrong the units are the bound: the index's distance from its weights, 0.3 to 0.6% in an ordinary week and 5.0%
  in one fill after one coin of two doubled. A fair price needs a bidder.
- **The roles are the rebalance's liveness.** Only the owner's and the guardian's Safes start, each start posting a
  price for every moving leg, weekly to quarterly per index. An index whose roles start nothing does not rebalance;
  no funds are at risk, and holders mint and exit throughout. A quote is fixed at its start, so its tolerance must
  cover six hours of market (the notice and the auction), or the proposal expires unfilled.
- **Stocks are priced by whoever quotes.** An Ondo stock is worth its share's price times its sValue, a Coinbase stock
  token its share's price times `multiplier()`; no contract reads either. A quote that misreads one stops its own
  proposal, or lets through a fill the units accept, never more.
- **An approved creator's index, and its weights.** No contract compares a creation's units with its weights; only
  approved wallets create, the team on the weights at the app's prices, and the creator starts no auction. A creator
  who changes the weights opens a distance on purpose: a lone fill under the roles' quote keeps at most the tolerance
  of what it trades, each rebalance, and holders have the 7 days' notice to leave.
- **Every key together** (the owner's Safe and an index's creator, the guardian silent or replaced) takes up to a
  fifth of a leg a week, after seven days of public notice, every exit open throughout (HK-4). The owner's pending
  guardian change survives a transfer of ownership (HK-16's record, left as it is).
- **Two hundred coins, and little room left.** An index holds up to 200 coins because one transaction carries no
  more. A wide index is never minted through the zap; `createAndIssue` was measured inside five sixths of the cap at
  125 legs and past the cap at 200, so the widest indexes are created and then issued; and a fill that wide fits a
  transaction only for an executor that already holds the coins.
- Whoever holds an index's whole supply, a share or more, can walk its units.
- **The guardian can stall rebalancing** with cancels until it is replaced, and by settling a sliver every week, each
  fill restarting `MIN_REBALANCE_INTERVAL`; a hostile guardian can also pause every mint until the owner replaces it.
  Neither moves funds or stops an exit.
- Fixed weights keep buying a collapsing coin until the guardian keeps it.
- **An issuer's corporate action is not accounted for in the units** (CF-3), and after an issuer's burn redeems and
  claims are paid first come, first served (CA-M3). Ondo can end a stock by a redemption paid only to its KYC'd
  redeemers. A Coinbase stock token is not one share.
- **Wrapped and bridged legs rest on their bridge or issuer**: Wormhole for its copies, Base's bridge for thirteen of
  Base's coins and cbETH, Ondo for every stock and ETF, Binance for every Binance-Peg coin, and the minters of
  Ethereum's other bridged tokens.
- **The chain's DEX adds its operators**, who can make that venue's legs revert or cost more; a leg can always name
  Uniswap instead.
- Small indexes rarely rebalance; an exit sent during an auction can be overtaken by the fill (RT-02); a request's
  surplus goes to the fastest filler; a minter can name itself referrer (RY-3, RW-4); a holder can top an index up
  through a fill (RW-5).
- The basket builder is one custody point; airdrops to an index are stranded; hooked V4 pools cannot be routed; zap
  gas grows with components and nothing on chain bounds it; the zap is pinned to Universal Router 2.0.0; the bytecode
  targets Cancun.

## 9. Earlier reviews

Every review of this code line since v5, all internal. Each record has a status table naming the regression
test of every testable finding; `CLAUDE.md`'s definition of done, item 6, lists every id family and where its tests
are.

| Record | Ids | Scope | Findings | Open |
|---|---|---|---:|---|
| `audits/internal/v5-review.md` | `V5-M1`, `V5-M2`, `V5-L1`..`V5-L3`, `V5-I1`..`V5-I4` | The weighted hub and factory | 9 | none; V5-L1 and V5-M1 retired with the Pyth-priced rebalance, V5-I4 with Pyth's check |
| `audits/internal/v5-logic-review.md` | `V5R-1`, `V5R-I1`, `V5R-I2` | The settlement's logic | 3 | none; V5R-1 retired with the Pyth-priced rebalance, V5R-I1 with Stage B |
| `audits/internal/security-audit-cf.md` | `CF-1`..`CF-8` | Whole repository | 8 | none; CF-3 is a known limitation, CF-2 and CF-8 retired with THORChain |
| `audits/internal/security-audit-xs.md` | `XS-1`..`XS-18` | Fees, scale, builder, keeper | 18 | none |
| `audits/internal/red-team-rx.md` | `RX-1`..`RX-67` | Whole system, adversarial | 67 | none; RX-3, RX-18 and RX-27 retired with the Pyth-priced rebalance |
| `audits/internal/restock-review-rs.md` | `RS-…` | The restock service and executor | 15 | none in code; RS-15's residue, a fee spike above twice the base fee, is the owner's call in the restock |
| `audits/internal/skills-audit-a7.md` | `A7-…`, `A1a-…` | The eight findings of the skills audit still open then | 8 | none |
| `audits/internal/rebalance-review-rb.md` | `RB-1`..`RB-5` | Rebalancing | 5 | none; RB-5 fixed (`test_RB5_noIndexIsAValidZapRecipient`), RB-3 retired with the Pyth-priced rebalance |
| `audits/internal/review-au.md` | `AU-1`..`AU-3` | Whole system | 3 | none; AU-2 retired with the Pyth-priced rebalance |
| `audits/internal/red-team-ry.md` | `RY-1`..`RY-9` | Whole system, adversarial | 9 | RY-3 (waits on the fee policy) |
| `audits/internal/red-team-rz.md` | `RZ-1`..`RZ-33` | Whole system, adversarial | 33 | none in code; RZ-17, RZ-26 and RZ-27 retired with the Pyth-priced rebalance |
| `audits/internal/protocol-docs-review-pd.md` | `PD-1`..`PD-14` | Every protocol used, against its own docs | 14 | none; ten retired with the non-EVM signers |
| `audits/internal/red-team-rw.md` | `RW-1`..`RW-10` | `src/` alone: the oracle-free mechanism, by reviewers who did not design it | 10 | RW-4, which is RY-3; RW-3 fixed in the hub, and closed by the quoted rebalance's clock |
| `audits/internal/consolidated-audit-ca.md` | `CA-…` | Whole repository at `5b7635f`, three passes and a follow-up | 61 | seventeen left as they are, each with its reason (below) |
| `audits/internal/attack-replay.md` | `HK-1`..`HK-20` | Twenty classes of attack, against the build of `19eb583`, by its author | 1 | none; HK-16 fixed, HK-15 retired with Pyth's check |
| `audits/internal/attack-replay-ii.md` | `HK-21`..`HK-26` | The exploits since and the chain's own DEX, by its author | 1 | none; HK-25 retired with Pyth's check |

Two reads of the Pyth-check build carry no ids; `CHANGELOG.md` records both. The author's read of the price reader and
the weight changes as an attacker found that a multiplier or a vault rate of zero valued a leg at nothing, so a leg
that left counted as free; such a value was made `UnusablePrice` (mutant PY28). It left four stated bounds as they
were: a wrong feed lowered the check on its token to the units', a creator's change of weights opened a distance its
own fill turned into at most the tolerance, the executor picked which update to post (narrowed to fifteen seconds by
HK-25), and a newer update posted ahead could revert a fill at the edge. A reviewer agent that had not seen the
author's reasoning found no critical or high finding; its fixes were the restart rule needing a settled fill (mutant
RS4), and in the keeper the weights read every round, a wider margin inside the tolerance (`ORACLE_LAG`) and stale
comments. The quoted rebalance retired the reader, the restart rule and `ORACLE_LAG` with all four bounds
(`audits/retired/quoted-rebalance.md`); the weight changes and the keeper's read of the weights every round stand.

Still open:

- **RY-3, RW-4** (informational, policy): a minter may name itself as referrer and take the referral share of the
  platform's fee. Deferred to the fee policy; a check on chain is dodged by a second wallet.
- **Of the consolidated audit**, seventeen left as they are, with their reasons in its record. Four are in the
  contracts of the primary scope: CA-M2 (the builder's `mint` takes the basket at the call, with no nonce), CA-S03 (a
  settlement during a builder's call, which needs a component that calls back), CA-S04 (a `cancel(id)` after a
  re-org closing another of the same requester's requests) and CA-S05 (a direct caller of `issue` or `redeem` cannot
  bind the amounts it previewed). The other thirteen are in the keeper, the restock, the checker and the scripts:
  CA-M9, CA-M11, CA-M15, CA-M19, CA-L3, CA-L4, CA-L5, CA-R2-01, CA-R2-05, CA-R2-06, CA-R2-07, CA-R2-08, CA-R2-19.
- Fixed since the oracle-free candidate's package: RW-3 and RB-5 (in `src/`), RZ-8, RZ-10, RZ-11, RZ-20 and RZ-21
  (keeper and restock), XA-34 and RZ-33. Retired since: V5-I4 (`audits/retired/pyth-check.md`), HK-15 and HK-25
  (`audits/retired/quoted-rebalance.md`), and PD-1 to PD-8, PD-11, PD-13, CA-M14, CA-R2-12, CA-R2-13, CA-L7 and CA-L8
  with the restock's non-EVM signers (`audits/retired/non-evm-restock.md`).

The reviews before v5 read v1 to v4: the v1 findings and the v2 rebalancing findings `R01`..`R23`, which have no
record of their own in `audits/` and live on as test names; the whole-repo audit (`XA..`,
`audits/internal/whole-repo-audit-xa.md`, triaged in `audits/internal/whole-repo-audit-xa-triage.md`); the first logic review (`LR..`); the deep audit
(`DA..`, triaged in `audits/internal/deep-audit-da-triage.md`); the verification review (`VR..`); the first security
audit (`CR-M01`, `CR-L..`, `CR-I..`, triaged in `audits/internal/security-audit-cr-triage.md`); the first red team
(`RT-01`..`RT-25`); and the red team of Stage A (`SA-01`..`SA-15`). Each id that still applies keeps a
regression test named after it. Stage B's families (`VLT`, `HUB`, `MOD`, `BNB`, `FAC`, `SOL`, `TRN`, `LG`, `BLS-1`)
and the swap-venue review's `SV` ids are retired in full, and no test may carry them. Eleven retirement records list the
ids whose mechanism is gone, with the test that went and the property that survives: `audits/retired/v3.md`,
`audits/retired/v4-stage-a.md`, `audits/retired/v4.md`, `audits/retired/stage-b.md`,
`audits/retired/thorchain.md`, `audits/retired/pancakeswap-zap-venue.md`, `audits/retired/oracle.md`,
`audits/retired/zap-ether.md`, `audits/retired/pyth-check.md`, `audits/retired/non-evm-restock.md` and
`audits/retired/quoted-rebalance.md`.

## 10. Assurance already done

- **Tests.** 663 unit, fuzz and invariant tests without an RPC, and the fork suites on all three chains' real
  tokens, Universal Routers and the chains' own DEXes (section 1's table). CI's gate
  is 100% of lines, statements, branches and functions on every file, mocks and scripts included. Invariant suites for
  the hub (the backing invariant under random issue, redeem, fees, claims, rebalances and freezes), `MintRequests` and
  the keeper's executor. The quote's suite: `test/WeightedHub.quote.t.sol`. Attack
  suites: `test/Attacks.t.sol`, `test/UniversalRouterSwaps.venues.t.sol` and
  `keeper/test/KeeperExecutor.attacks.t.sol`.
- **The state machine.** `test/WeightedHub.states.t.sol` takes every cell of the transition matrix.
- **The exact model.** `test/vectors/settlement.py` (written from the spec, standard library only) generates 455
  settlement vectors and 77 quote vectors that `test/WeightedMath.vectors.t.sol` replays against
  the contract word for word, and the keeper's port of the arithmetic replays too; `test/vectors/proofs.py` checks the
  proof's chain on the model in exact rationals.
- **Mutation gate.** 320 mutants as exact edits (`test/mutants/mutants.json`), all 320 killed, in CI. Each fix since
  `7a1d9c2` added its own: CW3 to CW12 (weights), FB1 to FB7 (the first issue), MP1 to MP7 (the pause), LV1 to LV24
  (the local venues), HK1 to HK10 (the replays), QR1 to QR4 (the quoted rebalance's clock), LT1 and LT2 (the owner's
  listing at once), and the keeper's. PY1 to
  PY25 and PY28 (the reader), CW1 and CW2, RS1 to RS4 (the restart), OV1 to OV10 (the sValue) and HK11 and HK12 went with
  Pyth's check (`audits/retired/quoted-rebalance.md`).
- **Static analysis.** `forge lint` with notes denied, Wake (`wake detect all src`, in CI) and Aderyn (run by hand)
  report nothing on `src/`; each suppression carries its reason where it stands.
- **End to end.** The keeper as its own process on an anvil fork of Ethereum, with requests filled in one batch
  against real pools: 45 of 45 checks on `914b262`, a build on which every fill carried Pyth's update. The test is
  converted to the quoted rebalance (the guardian starts every auction with a quote, the keeper starts nothing) and
  not yet run on the candidate. The
  restock's UniswapX buy, settled through the real V2 reactor with Uniswap's API, its cosigner and its filler faked
  (`keeper/test/e2e/uniswapx.mjs`), is not run on the candidate either.
- **Test networks.** Sepolia and Base Sepolia run this candidate, deployed from `a2bb0ab` by
  `script/testnet/deploy-testnets.sh` under the deployer's key, with an externally owned guardian
  (`docs/deployment.md`). No auction has been filled there yet: the keeper's executor is not deployed on either.

What has not been done: an external audit; a formal proof of the hub or of `WeightedMath` itself; a mainnet deployment; the keeper's end-to-end test on the candidate's changes, which needs an
archive node (`docs/design/keeper-chain-venues.md`); the keeper's auction path on BNB Chain and on Base; the owner's and
guardian's tooling and runbook for pricing a quote with each start (`docs/deployment.md`); a Hermes plan for the
keeper's own prices; a reading of who mints Base's USDT and can replace its code; the restock's UniswapX buy against
Uniswap's live API; and the app served on this candidate: it is wired to the test networks' deployments, encoding `localRoute`,
decoding the new errors and posting no Pyth update before a creation, and not yet served. `CLAUDE.md`'s "Before any mainnet" lists the rest.
