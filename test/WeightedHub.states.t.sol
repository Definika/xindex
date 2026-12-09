// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.24;

import {Clones} from "@openzeppelin/contracts/proxy/Clones.sol";
import {WeightedHub} from "../src/WeightedHub.sol";
import {IWeightedHub} from "../src/interfaces/IWeightedHub.sol";
import {IWeightedIndexFactory} from "../src/interfaces/IWeightedIndexFactory.sol";
import {IWeightedMath} from "../src/interfaces/IWeightedMath.sol";
import {IXindexErrors} from "../src/interfaces/IXindexErrors.sol";
import {WeightedTest} from "./WeightedTest.sol";
import {MockWeightedExecutor} from "./mocks/MockWeightedExecutor.sol";

/// @notice The rebalance state machine of `docs/design/rebalance-state-machine.md`: one test per state, taking
///         every action from it, then the clock's transitions and the invariants the matrix implies.
/// @dev The default index (ETH 50%, BTC 30%, USD 20%, $100 a token) with 100 tokens issued. A fill doubles every
///      component it may move: a gift, which clears the bar at any second of the auction and the quote at any
///      price, so the clock alone decides each cell. Each row test drives a fresh index into its state, tries every
///      start (with and without a keep mask, by a stranger and by the guardian or owner), both cancels and both
///      fills, reads the views, lets a holder issue and redeem, and then takes each transition that leaves the state.
///      The order of a start's checks (the caller, then the interval, then the proposal, then the mask) and of a
///      fill's (the clock before its bounds) is pinned by the cells where two checks would fire.
contract WeightedHubStatesTest is WeightedTest {
    /// @dev The six states, as the record defines them from `pendingRebalance`, `earliestRebalance` and the clock.
    enum State {
        Uninitialized,
        Interval,
        Open,
        Notice,
        Auction,
        Expired
    }

    WeightedHub index;
    MockWeightedExecutor executor;

    uint256 constant SHARES = 100e18;
    /// @dev Keeps the dollar leg: two components still move, so the mask is valid.
    uint256 constant KEEP_USD = 4;
    /// @dev Keeps ETH and BTC: one component left moving, refused (V5-L2).
    uint256 constant KEEP_TWO = 3;
    /// @dev Names a fourth component the index does not have, refused.
    uint256 constant KEEP_BEYOND = 8;

    uint256 delay;
    uint256 auction;
    /// @dev How many indexes `_fresh` made: each gets its own units, so its own CREATE2 salt.
    uint256 created;

    function setUp() public {
        _deploy();
        _listAll();
        executor = new MockWeightedExecutor();
        _fresh(_params());
        delay = index.REBALANCE_DELAY();
        auction = index.AUCTION_DURATION();
    }

    // ---------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------

    /// @dev A new index with 100 tokens issued. The ETH units differ by a wei per index, so each salt is new.
    function _fresh(IWeightedIndexFactory.IndexParams memory params) internal {
        IWeightedIndexFactory.ComponentSpec[] memory specs = _defaultSpecs();
        specs[0].units += created++;
        index = _create(specs, params);
        _issue(index, alice, SHARES);
    }

    /// @dev Drives the fresh `index` into `s` by the shortest path: the interval, a start by the owner, the clock.
    function _enter(State s) internal {
        if (s == State.Uninitialized) {
            index = WeightedHub(Clones.clone(factory.IMPLEMENTATION()));
            return;
        }
        if (s == State.Interval) return;
        vm.warp(index.earliestRebalance());
        if (s == State.Open) return;
        _start(owner, 0);
        (uint256 eta,) = index.pendingRebalance();
        if (s == State.Notice) return;
        if (s == State.Auction) {
            vm.warp(eta);
            return;
        }
        vm.warp(eta + auction + 1);
    }

    /// @dev Classifies `index` by its views and the clock, as the record's table does.
    function _stateOf() internal view returns (State) {
        if (index.componentTokens().length == 0) return State.Uninitialized;
        (uint256 eta,) = index.pendingRebalance();
        if (eta == 0) return block.timestamp < index.earliestRebalance() ? State.Interval : State.Open;
        if (block.timestamp < eta) return State.Notice;
        if (block.timestamp <= eta + auction) return State.Auction;
        return State.Expired;
    }

    /// @dev The index is in `s`, and `canStartRebalance` says so: true in Open and Expired alone.
    function _assertState(State s) internal view {
        assertEq(uint256(_stateOf()), uint256(s), "state");
        assertEq(index.canStartRebalance(), s == State.Open || s == State.Expired, "canStartRebalance");
    }

    /// @dev The bar `elapsed` seconds into an auction, from the math the index names.
    function _bar(uint256 elapsed) internal view returns (uint256) {
        return IWeightedMath(index.MATH()).barAt(elapsed);
    }

    function _assertViews(uint256 bar, uint256 eta, uint256 keepMask) internal view {
        assertEq(index.currentBar(), bar, "currentBar");
        (uint256 pendingEta, uint256 pendingMask) = index.pendingRebalance();
        assertEq(pendingEta, eta, "eta");
        assertEq(pendingMask, keepMask, "keepMask");
    }

    function _start(address who, uint256 keepMask) internal {
        uint256[] memory prices = _anyQuote(3);
        vm.prank(who);
        index.startRebalance(keepMask, prices, ANY_TOLERANCE);
    }

    function _startEmits(address who, uint256 keepMask, uint256 proposalId, uint256 id) internal {
        uint256[] memory prices = _anyQuote(3);
        vm.expectEmit(address(index));
        emit IWeightedHub.RebalanceStarted(proposalId, id, who, keepMask, block.timestamp + delay);
        vm.prank(who);
        index.startRebalance(keepMask, prices, ANY_TOLERANCE);
    }

    function _startReverts(address who, uint256 keepMask, bytes memory err) internal {
        uint256[] memory prices = _anyQuote(3);
        vm.expectRevert(err);
        vm.prank(who);
        index.startRebalance(keepMask, prices, ANY_TOLERANCE);
    }

    function _cancelEmits(address who, uint256 proposalId) internal {
        vm.expectEmit(address(index));
        emit IWeightedHub.RebalanceCancelled(proposalId, who);
        vm.prank(who);
        index.cancelRebalance();
    }

    function _cancelReverts(address who, bytes memory err) internal {
        vm.expectRevert(err);
        vm.prank(who);
        index.cancelRebalance();
    }

    /// @dev Twice the units of every component the pending rebalance may move, the most one fill adds. With no leg
    ///      kept the gain is above BAR_MAX, so the fill clears the bar from the auction's first second.
    function _fillUnits() internal view returns (uint256[] memory units) {
        units = index.recordedUnits();
        (, uint256 keepMask) = index.pendingRebalance();
        for (uint256 i = 0; i < units.length; ++i) {
            if ((keepMask >> i) & 1 == 0) units[i] *= 2;
        }
    }

    function _fill() internal {
        executor.execute(index, _fillUnits(), "");
    }

    /// @dev Both overloads revert `err`. The bounded one is given bounds of the wrong length, which it would refuse
    ///      (LengthMismatch) if it read them before the clock.
    function _fillReverts(bytes memory err) internal {
        uint256[] memory units = _fillUnits();
        vm.expectRevert(err);
        executor.execute(index, units, "");
        vm.expectRevert(err);
        executor.executeBounded(index, units, "", new uint256[](1));
    }

    /// @dev A holder issues, redeems, redeems skipping a leg and accrues the fees: none of them reads the rebalance.
    function _holdersMove() internal {
        _issue(index, alice, 1e18);
        vm.prank(alice);
        index.redeem(0.5e18, alice);
        vm.prank(alice);
        index.redeemSkipping(0.5e18, alice, 1);
        index.accrueFees();
    }

    function _unauthorized(address who) internal pure returns (bytes memory) {
        return abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, who);
    }

    function _invalidMask(uint256 keepMask) internal pure returns (bytes memory) {
        return abi.encodeWithSelector(IWeightedHub.InvalidKeepMask.selector, keepMask);
    }

    function _noPending() internal pure returns (bytes memory) {
        return abi.encodeWithSelector(IWeightedHub.NoPendingRebalance.selector);
    }

    // ---------------------------------------------------------------------
    // The rows: every action from every state
    // ---------------------------------------------------------------------

    /// @dev The bound cancel's row (CA-S02). From every state, a cancel that names the index's latest proposal does
    ///      exactly what the plain cancel does there: the same revert, or the same state. One that names any other
    ///      proposal is refused and leaves the state as it was.
    function test_aBoundCancelIsTheCancelOfTheProposalItNames() public {
        for (uint256 s = 0; s <= uint256(State.Expired); ++s) {
            _fresh(_params());
            _enter(State(s));
            uint256 latest = index.proposalCount();
            uint256 snapshot = vm.snapshotState();

            vm.prank(guardian);
            (bool plainOk, bytes memory plainAnswer) = address(index).call(abi.encodeWithSignature("cancelRebalance()"));
            State plainState = _stateOf();
            vm.revertToState(snapshot);

            vm.prank(guardian);
            (bool boundOk, bytes memory boundAnswer) =
                address(index).call(abi.encodeWithSignature("cancelRebalance(uint256)", latest));
            assertEq(boundOk, plainOk, "the same outcome");
            assertEq(boundAnswer, plainAnswer, "the same error");
            assertEq(uint256(_stateOf()), uint256(plainState), "the same state");
            vm.revertToState(snapshot);

            bytes memory refused = State(s) == State.Uninitialized
                ? abi.encodeWithSelector(IWeightedHub.NotInitialized.selector)
                : abi.encodeWithSelector(IWeightedHub.StaleProposal.selector, latest + 1, latest);
            vm.expectRevert(refused);
            vm.prank(guardian);
            index.cancelRebalance(latest + 1);
            _assertState(State(s));
        }
    }

    /// @dev Row 1. The implementation, or a clone the factory did not initialize: nothing moves (DA-22).
    function test_uninitialized_nothingMoves() public {
        _enter(State.Uninitialized);
        _assertState(State.Uninitialized);
        bytes memory err = abi.encodeWithSelector(IWeightedHub.NotInitialized.selector);
        _startReverts(stranger, 0, err);
        _startReverts(guardian, 0, err);
        _startReverts(stranger, KEEP_USD, err);
        _startReverts(guardian, KEEP_USD, err);
        _cancelReverts(stranger, err);
        _cancelReverts(guardian, err);
        _fillReverts(err);
        vm.expectRevert(err);
        index.issue(1, alice);
        vm.expectRevert(err);
        index.redeem(1, alice);
        vm.expectRevert(err);
        index.redeemSkipping(1, alice, 1);
        vm.expectRevert(err);
        index.accrueFees();
        _assertViews(0, 0, 0);
    }

    /// @dev Row 2. Inside the interval nobody starts. A stranger is refused as one, before the clock; the owner and
    ///      guardian by the interval, before the mask. Nothing is pending, so a cancel or a fill finds nothing,
    ///      whoever calls.
    function test_interval_theIntervalHoldsEveryone() public {
        uint256 earliest = index.earliestRebalance();
        vm.warp(earliest - 1);
        _assertState(State.Interval);
        bytes memory tooSoon = abi.encodeWithSelector(IWeightedHub.RebalanceTooSoon.selector, earliest);
        _startReverts(stranger, 0, _unauthorized(stranger));
        _startReverts(stranger, KEEP_USD, _unauthorized(stranger));
        _startReverts(owner, 0, tooSoon);
        _startReverts(guardian, 0, tooSoon);
        _startReverts(guardian, KEEP_USD, tooSoon);
        _startReverts(guardian, KEEP_BEYOND, tooSoon);
        _cancelReverts(stranger, _noPending());
        _cancelReverts(guardian, _noPending());
        _fillReverts(_noPending());
        _assertViews(0, 0, 0);
        _holdersMove();
        _assertState(State.Interval);
        assertEq(index.proposalCount(), 0);
        assertEq(index.rebalanceNonce(), 0);
    }

    /// @dev Row 3. Nothing holds the owner or guardian: either starts, with a mask or without. A stranger starts
    ///      nothing, with or without one, and the mask is checked only for a caller who may start.
    function test_open_onlyTheOwnerOrGuardianStarts() public {
        _enter(State.Open);
        _assertState(State.Open);
        _assertViews(0, 0, 0);
        _startReverts(stranger, 0, _unauthorized(stranger));
        _startReverts(stranger, KEEP_USD, _unauthorized(stranger));
        _startReverts(stranger, KEEP_BEYOND, _unauthorized(stranger));
        _startReverts(guardian, KEEP_TWO, _invalidMask(KEEP_TWO));
        _startReverts(guardian, KEEP_BEYOND, _invalidMask(KEEP_BEYOND));
        _cancelReverts(stranger, _noPending());
        _cancelReverts(guardian, _noPending());
        _fillReverts(_noPending());
        _holdersMove();
        _assertState(State.Open);

        uint256 snap = vm.snapshotState();
        _startEmits(owner, 0, 1, 1);
        _assertState(State.Notice);
        _assertViews(0, block.timestamp + delay, 0);
        vm.revertToState(snap);

        _startEmits(guardian, KEEP_USD, 1, 1);
        _assertState(State.Notice);
        _assertViews(0, block.timestamp + delay, KEEP_USD);
        assertEq(index.proposalCount(), 1);
    }

    /// @dev Row 4. During the notice only a cancel changes the state: every start by a role sees the proposal,
    ///      before the mask; a fill is not ready, before its bounds; a stranger can neither start nor cancel. A
    ///      cancel opens the index again at once: nothing holds the roles off after one.
    function test_notice_onlyACancelChangesTheState() public {
        _enter(State.Notice);
        _assertState(State.Notice);
        (uint256 eta,) = index.pendingRebalance();
        assertEq(eta, block.timestamp + delay);
        bytes memory pending = abi.encodeWithSelector(IWeightedHub.RebalancePending.selector, eta + auction);
        _startReverts(stranger, 0, _unauthorized(stranger));
        _startReverts(owner, 0, pending);
        _startReverts(guardian, 0, pending);
        _startReverts(guardian, KEEP_USD, pending);
        _startReverts(guardian, KEEP_BEYOND, pending);
        _cancelReverts(stranger, _unauthorized(stranger));
        _fillReverts(abi.encodeWithSelector(IWeightedHub.RebalanceNotReady.selector, eta));
        _assertViews(0, eta, 0);
        _holdersMove();
        _assertState(State.Notice);

        _cancelEmits(guardian, 1);
        _assertState(State.Open);
        _assertViews(0, 0, 0);
        assertEq(index.proposalCount(), 1);
        assertEq(index.rebalanceNonce(), 0);
        _startEmits(owner, 0, 2, 1);
        _assertState(State.Notice);
    }

    /// @dev Row 5. The auction ends by a fill or a cancel. A fill that changes nothing (V5-L2), or asks more than its
    ///      bound (DA-13), leaves the state as it was. The last second still fills, at the bar's floor, into the
    ///      interval.
    function test_auction_aFillOrACancelEndsIt() public {
        _enter(State.Auction);
        _assertState(State.Auction);
        (uint256 eta,) = index.pendingRebalance();
        assertEq(block.timestamp, eta);
        bytes memory pending = abi.encodeWithSelector(IWeightedHub.RebalancePending.selector, eta + auction);
        _startReverts(stranger, 0, _unauthorized(stranger));
        _startReverts(owner, 0, pending);
        _startReverts(guardian, 0, pending);
        _startReverts(guardian, KEEP_USD, pending);
        _startReverts(guardian, KEEP_BEYOND, pending);
        _cancelReverts(stranger, _unauthorized(stranger));
        _assertViews(_bar(0), eta, 0);
        _holdersMove();
        _assertState(State.Auction);

        uint256[] memory unchanged = index.recordedUnits();
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.GainBelowBar.selector, int256(0), _bar(0)));
        executor.execute(index, unchanged, "");
        _assertState(State.Auction);

        uint256[] memory units = _fillUnits();
        vm.expectPartialRevert(IWeightedHub.RebalanceMovedOn.selector);
        executor.executeBounded(index, units, "", new uint256[](3));
        _assertState(State.Auction);

        uint256 snap = vm.snapshotState();
        _cancelEmits(guardian, 1);
        _assertState(State.Open);
        vm.revertToState(snap);

        vm.warp(eta + auction);
        _assertState(State.Auction);
        assertEq(index.currentBar(), _bar(auction));
        assertGt(index.currentBar(), 0, "the bar never reaches zero");
        _fill();
        _assertState(State.Interval);
        _assertViews(0, 0, 0);
        assertEq(index.rebalanceNonce(), 1);
        assertEq(index.lastRebalance(), block.timestamp);
        assertEq(index.earliestRebalance(), block.timestamp + 7 days);
        assertEq(index.proposalCount(), 1);
    }

    /// @dev Row 6. After an auction nobody filled, the owner and guardian restart over the stale proposal at once,
    ///      or clear it, which leaves the index open (XA-02, XA-16, CR-I02, VR-04). A stranger does neither. The stale
    ///      proposal is still what `pendingRebalance` reports, and its quote is still the one `rebalanceQuote`
    ///      reports, though no fill can use it.
    function test_expired_theOwnerOrGuardianRestartsAtOnce() public {
        _enter(State.Expired);
        _assertState(State.Expired);
        (uint256 eta,) = index.pendingRebalance();
        uint256 end = eta + auction;
        assertEq(block.timestamp, end + 1);
        _startReverts(stranger, 0, _unauthorized(stranger));
        _startReverts(stranger, KEEP_USD, _unauthorized(stranger));
        _startReverts(guardian, KEEP_BEYOND, _invalidMask(KEEP_BEYOND));
        _startReverts(guardian, KEEP_TWO, _invalidMask(KEEP_TWO));
        _cancelReverts(stranger, _unauthorized(stranger));
        _fillReverts(abi.encodeWithSelector(IWeightedHub.RebalanceExpired.selector, end));
        _assertViews(0, eta, 0);
        _holdersMove();
        _assertState(State.Expired);

        uint256 snap = vm.snapshotState();
        _cancelEmits(guardian, 1);
        _assertState(State.Open);
        _assertViews(0, 0, 0);
        vm.revertToState(snap);

        snap = vm.snapshotState();
        _startEmits(owner, 0, 2, 1);
        _assertState(State.Notice);
        vm.revertToState(snap);

        _startEmits(guardian, KEEP_USD, 2, 1);
        _assertState(State.Notice);
        _assertViews(0, block.timestamp + delay, KEEP_USD);
        assertEq(index.rebalanceNonce(), 0);
    }

    // ---------------------------------------------------------------------
    // The clock
    // ---------------------------------------------------------------------

    /// @dev Every transition the clock makes, at its exact second: the interval's end, the auction's first and last
    ///      seconds, and its expiry, after which the roles restart in the same second.
    function test_theClockMovesTheStateAtExactSeconds() public {
        uint256 earliest = index.earliestRebalance();
        vm.warp(earliest - 1);
        _assertState(State.Interval);
        vm.warp(earliest);
        _assertState(State.Open);

        _start(owner, 0);
        (uint256 eta,) = index.pendingRebalance();
        uint256 end = eta + auction;
        vm.warp(eta - 1);
        _assertState(State.Notice);
        _fillReverts(abi.encodeWithSelector(IWeightedHub.RebalanceNotReady.selector, eta));
        vm.warp(eta);
        _assertState(State.Auction);
        assertEq(index.currentBar(), _bar(0));
        vm.warp(end);
        _assertState(State.Auction);
        assertEq(index.currentBar(), _bar(auction));
        _startReverts(guardian, 0, abi.encodeWithSelector(IWeightedHub.RebalancePending.selector, end));
        vm.warp(end + 1);
        _assertState(State.Expired);
        assertEq(index.currentBar(), 0);
        _fillReverts(abi.encodeWithSelector(IWeightedHub.RebalanceExpired.selector, end));
        _start(guardian, 0);
        _assertState(State.Notice);
    }

    // ---------------------------------------------------------------------
    // The invariants
    // ---------------------------------------------------------------------

    /// @dev Only the interval holds the owner and guardian off: after a cancel during the notice, during the auction
    ///      or of an expired proposal, a role starts again in the same second, and a proposal's eta is always after
    ///      `earliestRebalance`.
    function test_onlyTheIntervalHoldsTheRolesOff() public {
        for (uint256 s = uint256(State.Notice); s <= uint256(State.Expired); ++s) {
            _fresh(_params());
            _enter(State(s));
            vm.prank(guardian);
            index.cancelRebalance();
            _assertState(State.Open);
            _start(owner, 0);
            (uint256 eta,) = index.pendingRebalance();
            assertGt(eta, index.earliestRebalance());
            vm.warp(eta);
            _fill();
            _assertState(State.Interval);
        }
    }

    /// @dev The index's own interval is the wait before its first rebalance alone. Every fill after it starts
    ///      MIN_REBALANCE_INTERVAL, with a keep mask or without (XS-3, RW-3): the roles keep the cadence the index
    ///      names, and a sliver filled at an auction's last second holds the index off its weights for a week at
    ///      most.
    function test_aFillStartsOnlyTheMinimumInterval() public {
        IWeightedIndexFactory.IndexParams memory params = _params();
        params.rebalanceInterval = 30 days;
        _fresh(params);
        _enter(State.Open);
        assertEq(block.timestamp, index.lastRebalance() + 30 days);

        _start(guardian, KEEP_USD);
        (uint256 eta,) = index.pendingRebalance();
        // With the dollar leg kept, doubling the other two gains less than the bar's first second asks: one half-life
        // on, it clears.
        vm.warp(eta + 12 minutes);
        _fill();
        _assertState(State.Interval);
        assertEq(index.earliestRebalance(), block.timestamp + 7 days, "a masked fill: the floor");

        vm.warp(index.earliestRebalance());
        _start(owner, 0);
        (eta,) = index.pendingRebalance();
        vm.warp(eta);
        _fill();
        _assertState(State.Interval);
        assertEq(index.earliestRebalance(), block.timestamp + 7 days, "an unmasked fill: the floor too");
    }
}
