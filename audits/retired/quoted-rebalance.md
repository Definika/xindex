# Retirement record: the quoted rebalance

On 2026-12-09 the owner chose Reserve's way of pricing a rebalance ("lets build it that way than"), after asking how
Reserve and other index protocols price one without a feed for every asset, and whether index creators would then hold
power over other minters. No contract reads a price again. Pyth leaves `src/`: `PythPrices`, `IPythPrices`,
`IPythReader`, `IMultiplierToken` and `abi/PythPrices.json` are deleted, and the factory is built from its owner, its
guardian and the math alone (`WeightedIndexFactory(owner, guardian, math)`). In Pyth's place, every rebalance start is
the owner's or the guardian's and posts their quote (`startRebalance(keepMask, prices, tolerance)`), and a fill must
bring in, at the quote's prices, at least `1 − tolerance` of what it takes out (`BelowQuote`), as it must clear the bar.
A plain start, and with it every stranger's start, is gone.

It reverses the Pyth check of 2026-11-22 (`audits/retired/pyth-check.md`, `docs/design/pyth-check.md`), and, in part,
the oracle-free rebalance of 2026-11-10 (`audits/retired/oracle.md`): no contract reads a price, as then, but a
stranger can no longer open an auction without the roles' prices. Why: Pyth's feeds cover a part of what the lists hold
(265 of Base's 478 stocks, none of Base's other 213), serve stocks in US hours only, and need a paid Hermes plan for
every fill, and no provider prices all of the lists (`docs/design/rebalance.md`, section 10). Reserve's Index DTFs price
a rebalance the same way: governance sets each token's price range at a start, and no contract reads an oracle.

What changed in `src/`, besides the files deleted:

- **Every start is quoted.** `startRebalance(keepMask, prices, tolerance)` reverts `Unauthorized` for anyone but the
  owner or guardian, before the clock, and records the quote as `uint128` prices beside the proposal. `startRebalance(
  keepMask)`, the plain start, is removed. A fill and the preview check the quote whenever they settle; a later start
  replaces the prices of an earlier one, so no quote outlives its proposal.
- **No stranger clock.** `restartAllowedAt`, `_permissionlessAt` and the hold-off after a cancel or an expiry are gone:
  only the roles start, and nothing needs holding off. The owner and guardian restart in the second a cancel or an
  expiry leaves them, and `canStartRebalance()` answers whether they may. The state machine has six states where it
  had eight (`docs/design/rebalance-state-machine.md`).
- **Every fill restarts `MIN_REBALANCE_INTERVAL`.** An index waits its own interval before its first rebalance only.
  A fill, with a keep mask or without, under any quote, holds the next start off for a week (XS-3's floor, now for
  every fill), so a sliver filled under a quote that refuses every trade worth making holds an index off its weights
  for a week, not up to 91 days (RW-3, closed).
- **No check of a creation's weights.** `OffWeights`, `MAX_WEIGHT_DEVIATION` and `MAX_CREATION_PRICE_AGE` are gone. An
  index created off its weights can no longer be drained by its creator's own last-second fill, since the creator
  starts nothing and every fill is held to the roles' quote; creation stays open to approved wallets alone.
- **Weights change without an oracle.** `proposeWeights` no longer reverts `NoOracle`: the creator proposes, the
  change applies behind `WEIGHTS_DELAY`, and the next rebalance, under the roles' quote, moves the units to them.
- The hub takes `math` alone (`new WeightedHub(math)`), `WeightedMath.oracleCheck` and `MAX_ORACLE_TOLERANCE` are
  gone, and `IWeightedHub` loses `BelowOracleValue`, `StalePrice` and their neighbours. The factory's and the math's
  release hashes moved (CF-5); the zap's, the builder's and `MintRequests'` did not.

What it costs, said to the owner before the build: the guardian's Safe signs prices for each rebalance of each index,
weekly to quarterly; an index whose roles sign nothing does not rebalance, though no funds are at risk and holders mint
and exit throughout. A quote is fixed at its start, so the tolerance has to cover six hours of market (the notice and
the auction), and an accepted fill can cost the index the tolerance and the market's move since the start on top
(CA-M5). Creators gain no power: prices come from the owner and guardian alone.

## What went

The ids tested before the change, less those tested after it, are exactly these two.

| Id | What it fixed | The tests that went | What survives |
|---|---|---|---|
| HK-15 | A vault's rate raised by a donation passes Pyth's check, which valued a wrapped stock at its rate, and the fill is refused on units | `test_HK15_aVaultRateRaisedByADonationPassesNoFillTheUnitsRefuse` (`test/Attacks.t.sol`) | No contract reads a rate: the units' caps and the bar still bound any fill, at any price (`test_aQuoteOnlyRefusesWhatTheBarWouldAccept` and the bar's tests) |
| HK-25 | A fill read Pyth's prices of the last 15 seconds, a creation those of the last 60 | `test_HK25_aFillReadsTheLastFifteenSecondsAndACreationTheLastMinute` (`test/WeightedHub.oracle.t.sol`), `test_aStalePriceStopsTheFill`, `testFork_aStalePythPriceStopsAFill`; mutants HK11 and HK12 | Nothing: no price is read, so no filler chooses one. The quote's prices are the roles', fixed at the start |

Every test of `test/WeightedHub.oracle.t.sol`, `test/PythPrices.t.sol` and `keeper/test/KeeperExecutor.pyth.t.sol`
went with them, none carrying another id: the reader's feeds behind the listing delay, the price's confidence and age,
the Ondo leg's sValue and the vault's rate, the creation on its weights, the tolerance rising over the auction, and the
executor posting Pyth's update for its fee. So did the fork tests that read Pyth's contract
(`testFork_aFactoryOnTheBooksPythValuesAtItsStoredPrice`, `testFork_aFillIsCheckedAgainstPythsOwnContract`,
`testFork_ondoLegsAreValuedAtTheirShareTimesOndosSValue`), the oracle vectors of `test/vectors/settlement.py`
(`test_everyOracleCheckHoldsOrFailsAsTheExactModelSays`), the scripts' feed resolution
(`test_resolvePyth_isPinnedOnMainnetsAndOptionalElsewhere`, `test_resolveSharesOracle_isTheBooksWhereOndoHasOne`,
`test_deployWeighted_checkDeploymentRefusesAnotherPriceReader`, `test_theScriptProposesEachFeedOnce`,
`test_everyListedTokenHasAFeedButBasesUnpricedStocks`), `test_onlyThePriceReaderReadsPyth`, and the keeper's
`bot/pyth.mjs` with its node suite. The state machine's stranger cells went with the stranger's start:
`test_open_anyoneStartsWithoutAMask`, `test_cooldown_onlyTheOwnerOrGuardianStarts`,
`test_expiredHeld_onlyTheOwnerOrGuardianRestarts`, `test_expiredOpen_anyoneRestartsOverTheStaleProposal`,
`test_theCooldownAndTheIntervalNeverHoldAtOnce` and `test_aFillStartsTheIntervalItsMaskDecides`.

The mutants of the removed code went with it: M1, M2, M6, M13 and M14 (the stranger clock and the masked fill's
interval), PY1 to PY25 and PY28 (the reader, the oracle check and the creation check), CW1 and CW2 (weights only on a
factory with an oracle), RS1 to RS4 (the roles' short wait after a fill), KP1 to KP5 (the executor's Pyth update),
UO1 to UO5 (the bot's oracle check), PW1 to PW6 (the bot's update), HK11, HK12 and OV1 to OV10 (the reader's age, the
Ondo oracle and the bot's reading of the factory's feeds). M7, M8, Q1, Q2 and CH4 were rewritten for the new code, and QR1 to QR4 added (below).

Recorded by documentation alone, and retired with them: the known limitations of Pyth's check (a leg without a feed,
a stale or wide price, a corporate action stopping a fill that moves an Ondo leg, the feed's US hours), RW-3, which the
interval rule closes, and the design rule "Pyth can only refuse".

## What was re-targeted

| Id | What went | The test now |
|---|---|---|
| R15, VR-04 | A cancel held strangers off for `REBALANCE_DELAY`, so the roles had the first restart (`test_R15_VR04_cancelHoldsStrangersOff`) | `test_R15_VR04_aCancelHoldsStrangersOffAndNotTheRoles`: a cancel clears the proposal, the roles restart in the same second, and a stranger is refused as before |
| XA-02, XA-16, VR-04 | An expired auction held strangers off until its delay passed (`test_XA02_XA16_VR04_anExpiredAuctionHoldsStrangersOffUntilItsDelayPasses`) | `test_XA02_XA16_VR04_anExpiredAuctionHoldsStrangersOffForGood`: nothing fills it, strangers start nothing, the roles restart at once |
| R16 | Only the owner or guardian passed a keep mask (`test_R16_onlyTheOwnerOrGuardianPassesAKeepMask`) | `test_R16_onlyTheOwnerOrGuardianStarts`: every start, with a mask or without |
| XS-3 | A keep-mask fill restarted only `MIN_REBALANCE_INTERVAL`, for strangers too (`test_XS3_aKeepMaskFillRestartsOnlyTheMinimumIntervalForStrangers`) | `test_XS3_aKeepMaskFillRestartsOnlyTheMinimumInterval`, and `test_aFillStartsOnlyTheMinimumInterval` (`test/WeightedHub.states.t.sol`) for every fill |
| RW-3 | A sliver under a quote restarted the index's whole interval, a known limitation | `test_RW3_aSliverUnderAQuoteHoldsTheRolesOffAWeekNotAQuarter`; mutant QR1 |
| RZ-32 | The invariant handler tried a stranger at the hold-off's last second | The handler tries a stranger's start at every step and requires it refused, and `canStartRebalance()` to say when the roles may start (`test/WeightedHub.invariant.t.sol`) |
| A7-13 | `test_A713_noContractReadsAPrice` left out the price reader's files | It scans every file of `src/` and `abi/` again, none left out |
| XS-8 | The bot's hub slots were `_eta`, `_keepMask` and `_quoteProposal` | `test_XS8_theBotsHubSlotsAreTheHubs` (`keeper/test/KeeperExecutor.t.sol`) pins `_eta`, `_keepMask`, `_quote` (its length, and its prices two to a word from keccak256 of its slot) and `_quoteTolerance` |

## What stands in their place

- `test_noContractNamesPyth` (`test/Repo.t.sol`): no file of `src/` and no shipped ABI names Pyth, and the reader's
  files are gone. It carries no id: V5-I4, whose test said the same until 2026-11-22, stays retired
  (`audits/retired/pyth-check.md`).
- The quote's suite (`test/WeightedHub.quote.t.sol`) on every start: only the roles post one (Q3), a moving leg's price
  is never zero (Q4), the tolerance is under 100% (Q5), every fill and preview is held to it (Q1), and a later start
  replaces it (Q2, `test_aQuoteEndsWithItsProposal`, `test_aSecondQuoteReplacesTheFirst`).
- The interval: QR1 and QR2 hold the first rebalance to the index's own interval and every later one to
  `MIN_REBALANCE_INTERVAL`.
- The keeper: it sends no start. It fills the roles' auctions under their quote, and simulates an auction not open yet
  under a quote that refuses next to nothing (`M.anyQuoteState`, `test_theBotsAnyQuoteOpensAnAuctionNoStartHasOpened`,
  mutants QR3 and QR4) to put its needs on the restock's board ahead of it. Its own prices still come from Hermes,
  confirmed by Pyth's contract: Pyth is the keeper's business, not the protocol's.
