# The rebalance state machine

Step 1 of the logic-hardening plan agreed on 2026-10-29: write down the state machine `WeightedHub`'s rebalance
follows, as the contract defines it, and test every cell of its transition matrix, each test checked against mutants
of the hub. This record is the specification; `test/WeightedHub.states.t.sol` is the matrix. A later change to the
rebalance changes this record and the suite in the same commit.

The record was first written for the code at `ccf1da4` (the review branch of 2026-10-28), with eight states. It was
rewritten on 2026-12-09 for the quoted rebalance (`audits/retired/quoted-rebalance.md`): only the factory's owner or
guardian starts a rebalance, each start posting their quote, so the strangers' start, the hold-off that kept strangers
out after a cancel or an expiry (`restartAllowedAt`, `_permissionlessAt`) and the masked fill's flag (`_maskedFill`)
are gone. Cooldown left the states, and the two expired states became one: six remain.

The spec (`docs/design/custom-weights.md`, section 5, and `docs/design/rebalance.md`, section 10) and
ARCHITECTURE.md describe the lifecycle in prose. What this record adds is one table that names every state, every
action from it and the exact result, so a reviewer can see that no cell is unspecified and no test is missing.

## 1. The state

The rebalance keeps these words of storage, and only these calls move them:

| Storage | Written by | Meaning |
|---|---|---|
| `_eta` | `startRebalance` (`now + REBALANCE_DELAY`); cleared by a fill or a cancel | When the auction opens; zero while no proposal exists |
| `_keepMask` | `startRebalance`; cleared with `_eta` | The components the proposal keeps |
| `_quote`, `_quoteTolerance` | `startRebalance`, every start | The proposal's prices, zero for a kept component, and its tolerance; the clock never reads them |
| `lastRebalance` | `initialize` (creation); a fill (`now`) | When the last fill settled, or the index was created |
| `proposalCount` | `startRebalance` | Starts ever made, cancelled and expired ones included |
| `rebalanceNonce` | a fill | Fills ever settled |
| the initialized version | `initialize` | 1 for a clone the factory made; the implementation and a stray clone are not 1 |

Two quantities derive from them and the clock:

- `earliest = lastRebalance + (rebalanceNonce == 0 ? rebalanceInterval : MIN_REBALANCE_INTERVAL)`: the interval's
  end (`earliestRebalance()`). An index's own interval holds its first start alone; every fill, with a keep mask or
  without, under any quote, restarts `MIN_REBALANCE_INTERVAL` (XS-3, RW-3).
- `end = _eta + AUCTION_DURATION`: the auction's last fillable second.

The constants: `REBALANCE_DELAY` 2 hours, `AUCTION_DURATION` 4 hours, `MIN_REBALANCE_INTERVAL` 7 days, and the
index's own `rebalanceInterval` in [7, 91] days.

## 2. The six states

A state is a predicate on the storage and the clock. The six below partition every reachable configuration: an
index is always in exactly one of them, and `_stateOf` in the suite classifies an index from its public views alone.

| State | Condition | Who may start | `canStartRebalance` | `currentBar` | `pendingRebalance` |
|---|---|---|---|---|---|
| Uninitialized | the initialized version is not 1 | nobody | false | 0 | (0, 0) |
| Interval | `_eta == 0`, `now < earliest` | nobody | false | 0 | (0, 0) |
| Open | `_eta == 0`, `earliest <= now` | the owner or guardian, with a quote | true | 0 | (0, 0) |
| Notice | `_eta != 0`, `now < _eta` | nobody | false | 0 | (eta, mask) |
| Auction | `_eta <= now <= end` | nobody; a fill settles | false | `BAR_MAX` falling to the bar's floor | (eta, mask) |
| Expired | `_eta != 0`, `end < now` | the owner or guardian, with a quote | true | 0 | (eta, mask), stale |

Expired is a proposal nobody filled. No event marks the expiry and nothing clears it: the next start replaces it, a
cancel clears it, and `pendingRebalance` and `rebalanceQuote()` report it until then (the interface says so).
"Settled" and "cancelled" are not states: a fill lands in Interval, and a cancel in Open, since nothing holds the
roles off after one. A stranger starts in no state.

## 3. The transition matrix

Every action from every state. The columns are the hub's mutating rebalance calls, split by the caller (a stranger,
or the owner or guardian, whom `isOwnerOrGuardian` treats alike) and by the keep mask; "holders" is `issue`,
`redeem`, `redeemSkipping` and `accrueFees`, which read none of the rebalance's words. A cell names the error the
call reverts with, or the state it lands in. `start` is `startRebalance(keepMask, prices, tolerance)` with a valid
quote; `fill` is either `executeRebalance` overload.

| State | start, stranger | start, owner or guardian | start with mask, stranger | start with mask, owner or guardian | cancel, stranger | cancel, owner or guardian | fill | holders |
|---|---|---|---|---|---|---|---|---|
| Uninitialized | `NotInitialized` | `NotInitialized` | `NotInitialized` | `NotInitialized` | `NotInitialized` | `NotInitialized` | `NotInitialized` | `NotInitialized` |
| Interval | `Unauthorized` | `RebalanceTooSoon` | `Unauthorized` | `RebalanceTooSoon` | `NoPendingRebalance` | `NoPendingRebalance` | `NoPendingRebalance` | ok, Interval |
| Open | `Unauthorized` | Notice | `Unauthorized` | Notice | `NoPendingRebalance` | `NoPendingRebalance` | `NoPendingRebalance` | ok, Open |
| Notice | `Unauthorized` | `RebalancePending` | `Unauthorized` | `RebalancePending` | `Unauthorized` | Open | `RebalanceNotReady` | ok, Notice |
| Auction | `Unauthorized` | `RebalancePending` | `Unauthorized` | `RebalancePending` | `Unauthorized` | Open | Interval (see below) | ok, Auction |
| Expired | `Unauthorized` | Notice | `Unauthorized` | Notice | `Unauthorized` | Open | `RebalanceExpired` | ok, Expired |

What each landing writes:

- **Notice**, from a start: `_eta = now + REBALANCE_DELAY`, `_keepMask` the mask, `proposalCount + 1`, the quote
  (`_quote`, `_quoteTolerance`), then `RebalanceStarted(proposalCount, rebalanceNonce + 1, caller, mask, eta)` and
  `RebalanceQuoted(proposalCount, prices, tolerance)`. A start over an expired proposal replaces it and its quote.
- **Open**, from a cancel: `_eta` and `_keepMask` cleared, then `RebalanceCancelled(proposalCount, caller)`. The
  quote's words stay, but `rebalanceQuote()` reports nothing once `_eta` is zero, and the next start writes them
  over. Nothing else is written: no hold follows a cancel, and either role may start again in the same second.
- **Interval**, from a fill: the new units, `rebalanceNonce + 1`, `lastRebalance = now`, `_eta` and `_keepMask`
  cleared, then `Rebalanced`. `earliest` is now `MIN_REBALANCE_INTERVAL` after the fill, whatever its mask or quote.
- **Auction, unchanged**, from a fill that reverts after the clock: `GainBelowBar` for units that change nothing
  (V5-L2), `NothingToRebalance` on an index under one whole share (RW-1), `LegOutOfBounds`, `BelowQuote` when the
  fill brings in less than the proposal's quote asks, `RebalanceMovedOn` when the settlement outgrew the caller's
  bound (DA-13), `LengthMismatch` on a bound of the wrong length, and `RebalanceUnderfunded` or `CannotSendOut` after
  the callback. A revert writes nothing, so the proposal stands and the auction goes on.

A role's start whose quote is malformed reverts whatever the state: `LengthMismatch` when the prices are not one per
component, and `InvalidQuote` for a tolerance of 1e18 or more, both before the clock; and `InvalidQuote` for a moving
component priced at zero or above 2^128 − 1, after the mask, so only where the start would otherwise land, in Open and
Expired (`test/WeightedHub.quote.t.sol`).

Since 2026-11-21 a cancel can name its proposal: `cancelRebalance(proposalId)` (CA-S02). Naming the index's latest
proposal, it is the cancel of this matrix in every state, with the same revert or the same next state; naming any
other, it reverts `StaleProposal` and changes nothing. Its row is `test_aBoundCancelIsTheCancelOfTheProposalItNames`,
and the mutant that drops the check is C14.

A keep mask that names a component the index does not have, or leaves fewer than `MIN_COMPONENTS` moving, is
`InvalidKeepMask` for the owner or guardian in every state where a start reaches the mask check: Open and Expired.
In Interval it is `RebalanceTooSoon` and in Notice and Auction `RebalancePending`, because those checks come first;
for a stranger it is `Unauthorized` everywhere, because the caller is checked before anything else.

## 4. The clock

The clock moves the state at these exact seconds, and nothing else does:

| From | To | At | Pinned by |
|---|---|---|---|
| Interval | Open | `earliest` | a role's start at `earliest - 1` is `RebalanceTooSoon(earliest)`, at `earliest` it succeeds |
| Notice | Auction | `_eta` | a fill at `_eta - 1` is `RebalanceNotReady(eta)`, at `_eta` the bar is `BAR_MAX` |
| Auction | Expired | `end + 1` | at `end` a fill settles at the bar's floor and a start is `RebalancePending(end)`; at `end + 1` a fill is `RebalanceExpired(end)` and a role's start succeeds |

Before 2026-12-09 two more boundaries held strangers off, the end of a cancel's cooldown and `REBALANCE_DELAY` after
an expiry; both went with the strangers' start.

## 5. Invariants the matrix implies

The numbers are kept from the record's first version, so that a reference to one still names the same property.

- **I1. A proposal exists only after the interval.** `_eta != 0` implies `earliest <= now`: a start checks the
  interval before it writes `_eta`, and `earliest` moves only at a fill, which clears `_eta`. So no state has both a
  proposal and the interval running, and the matrix has no such row; a cancel lands in Open, never in Interval.
- **I2 and I3. Retired on 2026-12-09.** They bounded the strangers' cooldown against the proposal and the interval
  (`restartAllowedAt <= _eta`, and the cooldown and the interval never holding at once). The cooldown went with the
  strangers' start, and with it both properties and their test, `test_theCooldownAndTheIntervalNeverHoldAtOnce`.
  What stands in their place: only the interval holds the roles off (`test_onlyTheIntervalHoldsTheRolesOff`).
- **I4. The counters count one thing each.** `proposalCount` rises only at a start, by one; `rebalanceNonce` only at
  a fill, by one; a cancel and an expiry move neither.
- **I5. Holders never read the rebalance.** `issue`, `redeem`, `redeemSkipping`, `claim` and `accrueFees` succeed in
  every initialized state and leave the rebalance's words as they were. Nothing in the rebalance can freeze an exit.
- **I6. The order of a start's checks** is the caller, then the quote's length and tolerance, then the interval, then
  the proposal, then the mask, then each moving component's price; **of a cancel's**, the proposal, then the caller;
  **of a fill's**, the streaming accrual, then the clock (`NoPendingRebalance`, `RebalanceNotReady`,
  `RebalanceExpired`), then the settlement (`NothingToRebalance`, `LegOutOfBounds`, `GainBelowBar`), the quote
  (`BelowQuote`), the caller's bounds, and the backing after the callback. The order decides which error a caller
  sees, and the cells where two checks would fire pin it.

## 6. What else pins the cells, and what the suite adds

Tests outside the suite pin many of the cells, most under the id of the finding that put them there:

- the Uninitialized row: `test_DA22_CRI25_CRI33_anUninitializedCloneDoesNothing` (`test/WeightedHub.t.sol`);
- the interval's end: `test_startWaitsForTheInterval`; a start at the auction's last second:
  `test_startRefusesWhileAnAuctionIsLive`; the mask's two refusals: `test_startChecksTheKeepMask` and
  `test_V5L2_aKeepMaskMustLeaveTwoMoving`; only the roles start: `test_R16_onlyTheOwnerOrGuardianStarts`;
- the cancel cells: `test_R15_VR04_aCancelHoldsStrangersOffAndNotTheRoles`; the expiry:
  `test_XA02_XA16_VR04_anExpiredAuctionHoldsStrangersOffForGood` and `test_theOwnerRestartsAtOnceAfterAnExpiry`;
- the fill's clock: `test_executeChecksTheAuctionIsOpen` and `test_theBarHalvesEveryTwelveMinutesRoundedUp`; a fill
  that changes nothing: `test_V5L2_aFillThatChangesNothingCannotRestartTheInterval`; the bound:
  `test_DA13_theBoundedFill`; the interval after a fill: the two `test_XS3_` tests and
  `test_RW3_aSliverUnderAQuoteHoldsTheRolesOffAWeekNotAQuarter` (all in `test/WeightedHub.rebalance.t.sol`), and
  the first interval, the index's own: `test_theRebalanceIntervalIsTheIndexs` (`test/WeightedHub.fees.t.sol`);
- the quote: `test/WeightedHub.quote.t.sol`, which takes every start's quote, its refusals and its replacement;
- the invariant handler models the start rule under random interleavings: a stranger's start is refused at every
  step, and `canStartRebalance()` and `earliestRebalance()` agree with the model (`startMisjudged`,
  `restartMisjudged` in `test/WeightedHub.invariant.t.sol`).

`test/WeightedHub.states.t.sol` adds the whole matrix in one place, ten tests:

- one test per row (`test_uninitialized_nothingMoves`, `test_interval_theIntervalHoldsEveryone`,
  `test_open_onlyTheOwnerOrGuardianStarts`, `test_notice_onlyACancelChangesTheState`,
  `test_auction_aFillOrACancelEndsIt`, `test_expired_theOwnerOrGuardianRestartsAtOnce`), each driving a fresh index
  into its state, trying every column, reading the views, letting a holder issue, redeem, redeem skipping a leg and
  accrue fees, and then taking each transition that leaves the state, with its event and what it writes;
- `test_aBoundCancelIsTheCancelOfTheProposalItNames`: the bound cancel's row, from every state;
- `test_theClockMovesTheStateAtExactSeconds`: section 4, each boundary a second either side;
- `test_onlyTheIntervalHoldsTheRolesOff`: a cancel in the notice, in the auction and of an expiry, each followed by a
  role's start in the same second and a fill;
- `test_aFillStartsOnlyTheMinimumInterval`: on a 30-day index, the first start waits the index's interval, and a fill
  with a keep mask and one without each restart `MIN_REBALANCE_INTERVAL`.

The suite's `_stateOf` classifies an index from `pendingRebalance`, `earliestRebalance` and the clock exactly as
section 2 does, and every assertion of a state also asserts `canStartRebalance`, so the view and the table cannot
drift apart unnoticed. Every start in the suite posts a quote that refuses next to nothing, so the clock alone decides
each cell.

## 7. The mutants

Each mutant is one edit to `src/WeightedHub.sol`, committed as exact edits in `test/mutants/mutants.json`; CI's
mutation gate (`test/mutants/run.py`) applies each to a byte copy, runs `test/WeightedHub.states.t.sol` alone, requires
a test to fail, and restores the file from the bytes it read, never from git. The last column names the cells whose
assertions each edit contradicts, read from the suite; the gate's run is the result.

| Mutant | Edit in `src/WeightedHub.sol` | The cells that pin it |
|---|---|---|
| M3 | a start is refused only while `now < end`, so the auction's last second lets one in | the clock |
| M4 | a fill is refused from `end` on, instead of after it | the auction row |
| M5 | a fill is refused at `eta`, instead of before it | the auction row, the roles' restart, the minimum interval |
| M7 | a start checks the mask before the interval | the interval, notice and auction rows |
| M8 | a cancel checks the caller before the proposal | the interval and open rows |
| M9 | a fill does not write `lastRebalance` | the auction row, the minimum interval |
| M10 | a fill does not clear the proposal | the auction row, the roles' restart, the minimum interval |
| M12 | `canStartRebalance` drops its interval check | the interval row, the clock |
| M15 | `currentBar` reports 0 at the auction's last second | the auction row, the clock |
| M16 | `canStartRebalance` drops its initialized check | the uninitialized row |
| M17 | a start at `earliest` is too soon (`<=` for `<`) | every row entered at `earliest`, the clock |
| QR2 | an index's first rebalance waits only `MIN_REBALANCE_INTERVAL`, not its own interval | the minimum interval |

Retired on 2026-12-09 with the code they edited (`audits/retired/quoted-rebalance.md`): M1 and M2 (`_permissionlessAt`
dropping one of its two terms), M6 (a cancel of an expiry resetting the hold, VR-04), M13 (a stranger passing a keep
mask) and M14 (a masked fill not recording `_maskedFill`). M7 was rewritten: a start checked the caller last until
then, and M7 moved it before the mask; the caller comes first now, and M7 moves the mask before the interval. M8 was
rewritten to the cancel's current lines. QR1, which has every fill restart the index's whole interval, runs against
`test/WeightedHub.rebalance.t.sol`, where `test_RW3_aSliverUnderAQuoteHoldsTheRolesOffAWeekNotAQuarter` pins it.

The first run, on 2026-10-29, reported M4, M5, M6 and M17 as survivors because the runner's pattern for a failing
test stopped at the first `]` and those failures print a bracketed number (`RebalanceTooSoon(1801123200 [1.801e9])`);
the pattern was fixed, and the gate greps a failure as `\[FAIL.*\] (test_\w+)\(\)`.

## 8. Findings

- **M11 is no longer equivalent, and is not committed.** The first run's M11 dropped the line of
  `canStartRebalance` that answers false while a proposal is in its notice or auction; it was equivalent then,
  because the line after it, `_permissionlessAt`, was always later than the auction. That line is gone, and the
  pending check is now the view's last: dropping it would answer true in Notice and Auction, which the rows assert
  false.
- **No cell was unspecified and none behaved otherwise than the record says** on the first run of 2026-10-29, and the
  rewrite of 2026-12-09 kept that: every cell of section 3 and every boundary of section 4 is asserted as written.
- **Two things a reader could expect and the hub does not do**, both by design and already documented: no event
  marks an expiry (`RebalanceStarted`'s comment), and a cancel has no window or rate limit (DA-12, in CLAUDE.md's
  rule on admin power). Neither is a state-machine gap: the first is observable from `pendingRebalance` and the
  clock, the second is the guardian's trust assumption.
- **The roles are the only liveness.** With the strangers' start gone, an index whose owner and guardian start
  nothing stays in Open, and holders keep minting and exiting there. That is the cost the owner accepted on
  2026-12-09; the matrix has no cell by which anyone else moves an index out of Open.
