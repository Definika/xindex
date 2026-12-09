// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {SafeCast} from "@openzeppelin/contracts/utils/math/SafeCast.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {WeightedHub} from "../src/WeightedHub.sol";
import {IWeightedHub} from "../src/interfaces/IWeightedHub.sol";
import {IWeightedIndexFactory} from "../src/interfaces/IWeightedIndexFactory.sol";
import {IWeightedMath} from "../src/interfaces/IWeightedMath.sol";
import {IRebalanceExecutor} from "../src/interfaces/IRebalanceExecutor.sol";
import {IXindexErrors} from "../src/interfaces/IXindexErrors.sol";
import {WeightedTest} from "./WeightedTest.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {MockPausableToken} from "./mocks/MockPausableToken.sol";
import {MockSenderBlockToken} from "./mocks/MockAdminTokens.sol";
import {MockSelfLosingToken} from "./mocks/MockSelfTransferTokens.sol";
import {MockWeightedExecutor} from "./mocks/MockWeightedExecutor.sol";

/// @notice Delivers what a fill asks for, then claws one raw unit of a component back out of the index, as an issuer's
///         clawback inside the callback would.
contract ClawingExecutor is IRebalanceExecutor {
    uint256 internal immutable CLAWED;

    constructor(uint256 clawed) {
        CLAWED = clawed;
    }

    function execute(IWeightedHub index, uint256[] calldata newUnits) external {
        index.executeRebalance(newUnits, "");
    }

    function onXindexRebalance(uint256[] calldata, uint256[] calldata amountsIn, bytes calldata) external {
        address[] memory t = IWeightedHub(msg.sender).componentTokens();
        for (uint256 i = 0; i < t.length; ++i) {
            if (amountsIn[i] != 0) MockERC20(t[i]).mint(msg.sender, amountsIn[i]);
        }
        MockERC20(t[CLAWED]).burn(msg.sender, 1);
    }
}

/// @notice Delivers what a fill asks for out of the tokens it already holds and keeps no record of its own, so a measured
///         fill costs the hub's work and the token transfers alone.
contract HoldingExecutor is IRebalanceExecutor {
    using SafeERC20 for IERC20;

    function execute(IWeightedHub index, uint256[] calldata newUnits) external {
        index.executeRebalance(newUnits, "");
    }

    function onXindexRebalance(uint256[] calldata, uint256[] calldata amountsIn, bytes calldata) external {
        address[] memory t = IWeightedHub(msg.sender).componentTokens();
        for (uint256 i = 0; i < t.length; ++i) {
            if (amountsIn[i] != 0) IERC20(t[i]).safeTransfer(msg.sender, amountsIn[i]);
        }
    }
}

/// @notice Sends a fill with whatever ether it is given and delivers what the fill asks for, so a refused fill was
///         refused for its ether: from a caller with no callback, a fill reverts with or without it.
contract PayingExecutor is IRebalanceExecutor {
    /// @return filled Whether the hub took the fill, bounded by `maxAmountsIn` when `bounded`.
    function fill(IWeightedHub index, uint256[] calldata newUnits, bool bounded, uint256[] calldata maxAmountsIn)
        external
        payable
        returns (bool filled)
    {
        bytes memory call = bounded
            ? abi.encodeWithSignature("executeRebalance(uint256[],bytes,uint256[])", newUnits, bytes(""), maxAmountsIn)
            : abi.encodeWithSignature("executeRebalance(uint256[],bytes)", newUnits, bytes(""));
        (filled,) = address(index).call{value: msg.value}(call);
    }

    function onXindexRebalance(uint256[] calldata, uint256[] calldata amountsIn, bytes calldata) external {
        address[] memory t = IWeightedHub(msg.sender).componentTokens();
        for (uint256 i = 0; i < t.length; ++i) {
            if (amountsIn[i] != 0) MockERC20(t[i]).mint(msg.sender, amountsIn[i]);
        }
    }
}

/// @notice The weighted hub's rebalance: start, notice, auction, the fill an executor names, and cancellation. No
///         price is read anywhere: only the tests know what the market says, as an executor would.
/// @dev The default index (ETH 50%, BTC 30%, USD 20%, $100 a token) with 100 tokens issued. In most tests the market
///      has taken ETH to $2,500, which makes a token worth $112.50. The fair fill, the one a competitive executor
///      names, puts it on its weights without changing its value there: 0.0225 ETH, 0.0005625 BTC and 22.5 USD a
///      token, selling a tenth of the ETH units and buying an eighth more of the other two. Its weighted gain is
///      0.62%, the index's distance from its weights, which the bar falls to 4,618 seconds into the auction. At the
///      starting prices the index is on its weights, and no fill that takes value there is accepted.
contract WeightedHubRebalanceTest is WeightedTest {
    WeightedHub index;
    MockWeightedExecutor executor;

    uint256 constant SHARES = 100e18;
    uint256 constant WAD = 1e18;
    /// @dev The fair fill's gain with ETH at $2,500, from the exact model (`test/vectors/settlement.py`).
    int256 constant FAIR_GAIN = 6_200_983_072_916_666;
    /// @dev The first second of the auction at which the bar is at or under that gain.
    uint256 constant FAIR_SECOND = 4618;
    /// @dev The bar at the auction's last second.
    uint256 constant BAR_FLOOR = 476_837_158_204;

    function setUp() public {
        _deploy();
        _listAll();
        index = _create(_defaultSpecs());
        _issue(index, alice, SHARES);
        executor = new MockWeightedExecutor();
    }

    // ---------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------

    /// @dev Starts a rebalance once the interval has passed and warps `into` seconds into its auction.
    function _open(uint256 keepMask, uint256 into) internal {
        vm.warp(index.lastRebalance() + index.MIN_REBALANCE_INTERVAL());
        if (keepMask != 0) vm.prank(guardian);
        _startRebalance(index, keepMask);
        (uint256 eta,) = index.pendingRebalance();
        vm.warp(eta + into);
    }

    /// @dev Halfway through the auction, where the bar has halved ten times: 0.049%.
    function _midpoint() internal view returns (uint256) {
        return index.AUCTION_DURATION() / 2;
    }

    /// @dev The fair fill with ETH at $2,500 and the rest where it was.
    function _fair() internal view returns (uint256[] memory) {
        return _onWeights(index, _market(2500, BTC_PRICE, USD_PRICE));
    }

    function _units() internal view returns (uint256[] memory units) {
        (, units) = index.components();
    }

    function _three(uint256 a, uint256 b, uint256 c) internal pure returns (uint256[] memory u) {
        u = new uint256[](3);
        (u[0], u[1], u[2]) = (a, b, c);
    }

    /// @dev What `units` of the default components are worth at `prices`, at the prices' scale.
    function _value(uint256[] memory units, uint256[] memory prices) internal pure returns (uint256 value) {
        for (uint256 i = 0; i < units.length; ++i) {
            value += units[i] * prices[i];
        }
    }

    /// @dev Mints `to` the basket for `shares` of `hub`, approved to the hub, and returns it: the test issues.
    function _fund(WeightedHub hub, address to, uint256 shares) internal returns (uint256[] memory basket) {
        address[] memory tokens = hub.componentTokens();
        basket = hub.previewIssue(shares);
        vm.startPrank(to);
        for (uint256 i = 0; i < tokens.length; ++i) {
            MockERC20(tokens[i]).mint(to, basket[i]);
            MockERC20(tokens[i]).approve(address(hub), basket[i]);
        }
        vm.stopPrank();
    }

    // ---------------------------------------------------------------------
    // Start
    // ---------------------------------------------------------------------

    function test_startWaitsForTheInterval() public {
        uint256 earliest = index.lastRebalance() + index.MIN_REBALANCE_INTERVAL();
        vm.warp(earliest - 1);
        assertFalse(index.canStartRebalance());
        _startRebalanceExpecting(
            abi.encodeWithSelector(IWeightedHub.RebalanceTooSoon.selector, earliest), owner, index, 0
        );

        vm.warp(earliest);
        assertTrue(index.canStartRebalance());
        vm.expectEmit(address(index));
        emit IWeightedHub.RebalanceStarted(1, 1, owner, 0, earliest + 2 hours);
        _startRebalanceAs(owner, index, 0);
        (uint256 eta, uint256 keepMask) = index.pendingRebalance();
        assertEq(eta, earliest + 2 hours);
        assertEq(keepMask, 0);
        assertEq(index.proposalCount(), 1);
        assertFalse(index.canStartRebalance());
    }

    function test_startRefusesWhileAnAuctionIsLive() public {
        _open(0, 0);
        (uint256 eta,) = index.pendingRebalance();
        vm.warp(eta + index.AUCTION_DURATION());
        _startRebalanceExpecting(
            abi.encodeWithSelector(IWeightedHub.RebalancePending.selector, eta + index.AUCTION_DURATION()),
            guardian,
            index,
            0
        );
    }

    function test_startChecksTheKeepMask() public {
        vm.warp(index.lastRebalance() + index.MIN_REBALANCE_INTERVAL());
        _startRebalanceExpecting(abi.encodeWithSelector(IWeightedHub.InvalidKeepMask.selector, 8), guardian, index, 8);
        _startRebalanceExpecting(abi.encodeWithSelector(IWeightedHub.InvalidKeepMask.selector, 7), guardian, index, 7);
        _startRebalanceAs(guardian, index, 4);
        (, uint256 keepMask) = index.pendingRebalance();
        assertEq(keepMask, 4);
    }

    /// @dev V5-L2: a keep mask must leave two components moving. One alone has nothing to trade against, so a fill of
    ///      it could only restart MIN_REBALANCE_INTERVAL: a stall for the guardian.
    function test_V5L2_aKeepMaskMustLeaveTwoMoving() public {
        vm.warp(index.lastRebalance() + index.MIN_REBALANCE_INTERVAL());
        _startRebalanceExpecting(abi.encodeWithSelector(IWeightedHub.InvalidKeepMask.selector, 6), guardian, index, 6);
        _startRebalanceExpecting(abi.encodeWithSelector(IWeightedHub.InvalidKeepMask.selector, 3), guardian, index, 3);
        _startRebalanceAs(guardian, index, 1);
    }

    /// @dev R16: a keep mask is the owner's or guardian's alone. Since every start carries their quote, so is every
    ///      start: a stranger is refused with a mask and without one, the moment the roles may start.
    function test_R16_onlyTheOwnerOrGuardianStarts() public {
        vm.warp(index.lastRebalance() + index.MIN_REBALANCE_INTERVAL());
        assertTrue(index.canStartRebalance());
        bytes memory refused = abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, stranger);
        _startRebalanceExpecting(refused, stranger, index, 1);
        _startRebalanceExpecting(refused, stranger, index, 0);
        _startRebalanceAs(owner, index, 1);
    }

    /// @dev A rebalance pays nobody for a price, so none of its entry points takes ether and the index never holds
    ///      any: a start, a fill and a bounded fill sent with a wei all revert, and each goes through without it. The
    ///      fills go through an executor that delivers: sent from this contract, which has no callback, they reverted
    ///      whether or not they took ether, and the check passed with either overload made payable.
    function test_noRebalanceEntryPointTakesEther() public {
        vm.warp(index.lastRebalance() + index.MIN_REBALANCE_INTERVAL());
        vm.deal(address(this), 2);
        vm.deal(owner, 1);
        bytes memory start = abi.encodeCall(index.startRebalance, (0, _anyQuote(3), ANY_TOLERANCE));
        vm.prank(owner);
        (bool started,) = address(index).call{value: 1}(start);
        assertFalse(started, "a start takes no ether");
        _startRebalance(index, 0);
        (uint256 eta,) = index.pendingRebalance();
        vm.warp(eta + _midpoint());
        uint256[] memory fair = _fair();
        (,,, uint256[] memory in_) = index.previewRebalance(fair);
        PayingExecutor payer = new PayingExecutor();
        assertFalse(payer.fill{value: 1}(index, fair, false, in_), "a fill takes no ether");
        assertFalse(payer.fill{value: 1}(index, fair, true, in_), "nor does a bounded fill");
        assertEq(address(index).balance, 0);

        uint256 snapshot = vm.snapshotState();
        assertTrue(payer.fill(index, fair, false, in_), "without ether the fill settles");
        vm.revertToState(snapshot);
        assertTrue(payer.fill(index, fair, true, in_), "and so does the bounded one");
    }

    // ---------------------------------------------------------------------
    // Cancel and restart
    // ---------------------------------------------------------------------

    /// @dev R15, VR-04: a cancel used to hold strangers off for REBALANCE_DELAY, so the owner and guardian had the first
    ///      restart. Strangers never start now, so nothing needs holding: a cancel clears the proposal, the roles may
    ///      restart in the same second, and a stranger is refused as before.
    function test_R15_VR04_aCancelHoldsStrangersOffAndNotTheRoles() public {
        vm.expectRevert(IWeightedHub.NoPendingRebalance.selector);
        vm.prank(guardian);
        index.cancelRebalance();

        _open(0, 0);
        vm.expectRevert(abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, stranger));
        vm.prank(stranger);
        index.cancelRebalance();

        vm.expectEmit(address(index));
        emit IWeightedHub.RebalanceCancelled(1, guardian);
        vm.prank(guardian);
        index.cancelRebalance();
        (uint256 eta,) = index.pendingRebalance();
        assertEq(eta, 0);
        (uint256[] memory quote, uint256 tolerance) = index.rebalanceQuote();
        assertEq(quote.length, 0, "the quote went with the proposal");
        assertEq(tolerance, 0);

        assertTrue(index.canStartRebalance());
        _startRebalanceExpecting(
            abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, stranger), stranger, index, 0
        );
        _startRebalanceAs(owner, index, 0);
        vm.prank(owner);
        index.cancelRebalance();
        _startRebalanceAs(guardian, index, 0);
        assertEq(index.proposalCount(), 3);
    }

    /// @dev CA-S02: a cancel named no proposal, so it cancelled whichever was pending when it landed. A Safe's cancel
    ///      lands hours after it is signed: by then the other role had cancelled that proposal and started one of its
    ///      own, and the late cancel removed that one instead. The bound cancel names the proposal its signers read.
    ///      It is refused once another has replaced it, leaving that one as it stands, and for the proposal it names
    ///      it is the cancel it always was.
    function test_CAS02_aCancelBoundToItsProposalSparesTheNext() public {
        _open(0, 0);
        uint256 reviewed = index.proposalCount();
        vm.prank(guardian);
        index.cancelRebalance();
        _startRebalanceAs(guardian, index, 4);
        (uint256 eta, uint256 keepMask) = index.pendingRebalance();

        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.StaleProposal.selector, reviewed, reviewed + 1));
        vm.prank(owner);
        index.cancelRebalance(reviewed);
        (uint256 etaAfter, uint256 maskAfter) = index.pendingRebalance();
        assertEq(etaAfter, eta, "the guardian's proposal stands");
        assertEq(maskAfter, keepMask, "with its mask");

        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.StaleProposal.selector, reviewed + 2, reviewed + 1));
        vm.prank(owner);
        index.cancelRebalance(reviewed + 2);
        vm.expectRevert(abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, stranger));
        vm.prank(stranger);
        index.cancelRebalance(reviewed + 1);

        vm.expectEmit(address(index));
        emit IWeightedHub.RebalanceCancelled(reviewed + 1, owner);
        vm.prank(owner);
        index.cancelRebalance(reviewed + 1);
        (etaAfter,) = index.pendingRebalance();
        assertEq(etaAfter, 0, "bound to the pending proposal, it cancels it");

        vm.expectRevert(IWeightedHub.NoPendingRebalance.selector);
        vm.prank(owner);
        index.cancelRebalance(reviewed + 1);
    }

    /// @dev XA-02, XA-16, VR-04: an auction nobody filled expires, and nothing fills it. Strangers, once held off for
    ///      REBALANCE_DELAY after it, are held off for good; the owner and guardian restart at once, and a cancel of
    ///      the expired proposal holds nobody off either.
    function test_XA02_XA16_VR04_anExpiredAuctionHoldsStrangersOffForGood() public {
        _open(0, 0);
        (uint256 eta,) = index.pendingRebalance();
        uint256 end = eta + index.AUCTION_DURATION();

        vm.warp(end + 1);
        uint256[] memory fair = _fair();
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.RebalanceExpired.selector, end));
        executor.execute(index, fair, "");
        assertEq(index.currentBar(), 0);
        assertTrue(index.canStartRebalance(), "the roles may restart");
        _startRebalanceExpecting(
            abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, stranger), stranger, index, 0
        );

        vm.prank(guardian);
        index.cancelRebalance();
        assertTrue(index.canStartRebalance());

        vm.warp(end + 2 hours);
        _startRebalanceExpecting(
            abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, stranger), stranger, index, 0
        );
        _startRebalanceAs(owner, index, 0);
    }

    function test_theOwnerRestartsAtOnceAfterAnExpiry() public {
        _open(0, 0);
        (uint256 eta,) = index.pendingRebalance();
        vm.warp(eta + index.AUCTION_DURATION() + 1);
        _startRebalanceAs(owner, index, 0);
        assertEq(index.proposalCount(), 2);
    }

    // ---------------------------------------------------------------------
    // The auction's clock and its bar
    // ---------------------------------------------------------------------

    function test_executeChecksTheAuctionIsOpen() public {
        uint256[] memory fair = _fair();
        vm.expectRevert(IWeightedHub.NoPendingRebalance.selector);
        executor.execute(index, fair, "");
        vm.expectRevert(IWeightedHub.NoPendingRebalance.selector);
        index.previewRebalance(fair);

        vm.warp(index.lastRebalance() + index.MIN_REBALANCE_INTERVAL());
        _startRebalance(index, 0);
        (uint256 eta,) = index.pendingRebalance();
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.RebalanceNotReady.selector, eta));
        executor.execute(index, fair, "");
        assertEq(index.currentBar(), 0, "not open yet");
    }

    /// @dev The bar starts at a half, halves every twelve minutes along a straight line within each, and rounds up.
    ///      It never reaches zero, so a fill always has to gain something.
    function test_theBarHalvesEveryTwelveMinutesRoundedUp() public {
        _open(0, 0);
        (uint256 eta,) = index.pendingRebalance();
        assertEq(index.currentBar(), 0.5e18);
        vm.warp(eta + 12 minutes);
        assertEq(index.currentBar(), 0.25e18);
        vm.warp(eta + 6 minutes);
        assertEq(index.currentBar(), 0.375e18, "halfway through a halving, three quarters of where it began");
        vm.warp(eta + 2 hours);
        assertEq(index.currentBar(), 488_281_250_000_000, "ten halvings: 0.5 / 1,024");
        vm.warp(eta + 4 hours);
        assertEq(index.currentBar(), BAR_FLOOR, "twenty halvings, 476,837,158,203.125, rounded up");
        vm.warp(eta + 4 hours - 1);
        assertEq(index.currentBar(), 477_499_432_034);
        // One second in: 0.5e18 * 1,439 / 1,440 = 499,652,777,777,777,777.78, rounded up.
        vm.warp(eta + 1);
        assertEq(index.currentBar(), 499_652_777_777_777_778);

        IWeightedMath math = IWeightedMath(index.MATH());
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.AuctionOver.selector, 4 hours + 1));
        math.barAt(4 hours + 1);
    }

    // ---------------------------------------------------------------------
    // The fill
    // ---------------------------------------------------------------------

    /// @dev The fair fill, to the raw unit: the executor names the units, the index sends a tenth of its ETH, asks for
    ///      an eighth more BTC and USD, and records exactly the units named.
    function test_aFairFillSettlesToTheUnit() public {
        _open(0, _midpoint());
        uint256[] memory fair = _fair();
        assertEq(fair, _three(0.0225e18, 0.0005625e8, 22.5e6));
        uint256[] memory out = _three(0.0025e18 * 100, 0, 0);
        uint256[] memory in_ = _three(0, 0.0000625e8 * 100, 2.5e6 * 100);

        vm.expectEmit(address(index));
        emit IWeightedHub.Rebalanced(1, 1, address(executor), 488_281_250_000_000, FAIR_GAIN, fair, out, in_);
        executor.execute(index, fair, "");

        assertEq(executor.lastAmountsOut(), out);
        assertEq(executor.lastAmountsIn(), in_);
        assertEq(index.recordedUnits(), fair);
        assertEq(eth.balanceOf(address(executor)), 0.25e18, "the executor was paid the ETH");
        assertEq(eth.balanceOf(address(index)), 2.25e18);
        assertEq(btc.balanceOf(address(index)), 0.05625e8);
        assertEq(usd.balanceOf(address(index)), 2250e6);
        assertEq(index.rebalanceNonce(), 1);
        assertEq(index.lastRebalance(), block.timestamp);
        (uint256 eta,) = index.pendingRebalance();
        assertEq(eta, 0);
        assertEq(index.currentBar(), 0);
    }

    /// @dev The bar decides when a fill clears: the fair fill is refused a second before the bar reaches its gain, and
    ///      accepted the second it does. Whoever is ready then settles; nobody has to say what ETH is worth.
    function test_theBarDecidesWhenAFillClears() public {
        _open(0, 0);
        (uint256 eta,) = index.pendingRebalance();
        uint256[] memory fair = _fair();
        IWeightedMath math = IWeightedMath(index.MATH());

        vm.warp(eta + FAIR_SECOND - 1);
        uint256 bar = math.barAt(FAIR_SECOND - 1);
        assertGt(int256(bar), FAIR_GAIN);
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.GainBelowBar.selector, FAIR_GAIN, bar));
        index.previewRebalance(fair);
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.GainBelowBar.selector, FAIR_GAIN, bar));
        executor.execute(index, fair, "");

        _warpToFirstFill(index, fair);
        assertEq(block.timestamp, eta + FAIR_SECOND);
        (uint256 barNow, int256 gain,,) = index.previewRebalance(fair);
        assertEq(gain, FAIR_GAIN);
        assertLe(int256(barNow), FAIR_GAIN);
        executor.execute(index, fair, "");
        assertEq(index.rebalanceNonce(), 1);
    }

    /// @dev A fill that gives every component twice its units, the most one fill may add, gains more than the bar's
    ///      first second asks: the auction starts above anything a trade could offer, and falls to meet it.
    function test_onlyAGiftClearsTheBarsFirstSecond() public {
        _open(0, 0);
        uint256[] memory fair = _fair();
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.GainBelowBar.selector, FAIR_GAIN, 0.5e18));
        executor.execute(index, fair, "");

        uint256[] memory doubled = _three(2 * ETH_UNITS, 2 * BTC_UNITS, 2 * USD_UNITS);
        (, int256 gain, uint256[] memory out,) = index.previewRebalance(doubled);
        assertEq(gain, 533_333_333_333_333_333, "L(1) = 1 - 1/2 + 1/3 - 3/10");
        assertEq(out, _three(0, 0, 0), "the executor is paid nothing");
        executor.execute(index, doubled, "");
        assertEq(index.recordedUnits(), doubled);
    }

    /// @dev V5-L2: a fill that changes nothing has no gain, so it cannot restart the interval, at any second of the
    ///      auction; nor can one that takes more than it gives.
    function test_V5L2_aFillThatChangesNothingCannotRestartTheInterval() public {
        _open(0, index.AUCTION_DURATION());
        uint256 last = index.lastRebalance();
        uint256[] memory unchanged = index.recordedUnits();
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.GainBelowBar.selector, int256(0), BAR_FLOOR));
        index.previewRebalance(unchanged);
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.GainBelowBar.selector, int256(0), BAR_FLOOR));
        executor.execute(index, unchanged, "");

        // The fair fill run backwards buys the ETH the market sells dear and pays in what it holds cheap: a loss of
        // weighted units, refused whatever the second.
        uint256[] memory backwards = _three(0.0275e18, 44_444, 17_777_777);
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedHub.GainBelowBar.selector, int256(-11_244_803_736_091_740), BAR_FLOOR)
        );
        executor.execute(index, backwards, "");
        assertEq(index.lastRebalance(), last);
        assertEq(index.rebalanceNonce(), 0);
    }

    /// @dev V5-M2: the cap counts units. Whatever the executor offers in return, a fill leaves a component with at
    ///      least four fifths of its units: one raw unit under that is refused, and exactly that is the most it takes.
    function test_V5M2_aFillTakesAtMostAFifthOfALegsUnits() public {
        _open(0, index.AUCTION_DURATION());
        uint256 lowest = 0.02e18;
        uint256[] memory greedy = _three(lowest - 1, 2 * BTC_UNITS, 2 * USD_UNITS);
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedHub.LegOutOfBounds.selector, 0, lowest - 1, lowest, 2 * ETH_UNITS)
        );
        executor.execute(index, greedy, "");

        greedy[0] = lowest;
        executor.execute(index, greedy, "");
        assertEq(eth.balanceOf(address(executor)), 0.005e18 * 100, "a fifth of the ETH, to the raw unit");
        assertEq(index.recordedUnits()[0], lowest);
    }

    /// @dev RX-15: a fill at most doubles a component's units. So a coin anyone can mint for nothing, whatever it is
    ///      worth, cannot be poured into the index without limit to draw the other components out.
    function test_RX15_aFillAtMostDoublesALeg() public {
        _open(0, index.AUCTION_DURATION());
        uint256[] memory flooded = _three(ETH_UNITS, BTC_UNITS, 2 * USD_UNITS + 1);
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedHub.LegOutOfBounds.selector, 2, 2 * USD_UNITS + 1, 16e6, 2 * USD_UNITS)
        );
        executor.execute(index, flooded, "");

        // Doubled, the worthless leg's gain pays for a tenth of the other two at most: 0.2 * L(1) against 0.8 * L(x).
        flooded = _three(0.0225e18, 0.00045e8, 2 * USD_UNITS);
        (, int256 gain,,) = index.previewRebalance(flooded);
        assertGt(gain, 0);
        flooded = _three(0.02e18, 0.0004e8, 2 * USD_UNITS);
        vm.expectPartialRevert(IWeightedHub.GainBelowBar.selector);
        index.previewRebalance(flooded);
    }

    /// @dev Units already near the top of the 96 bits the hub records stop the fill rather than wrap, and the math
    ///      itself stops, so a preview never accepts units a fill could not write (V5-L3, RX-61).
    function test_V5L3_RX61_unitsBeyondUint96StopTheFill() public {
        uint256 top = type(uint96).max;
        uint256[] memory units = new uint256[](2);
        units[0] = top / 2;
        units[1] = top * 9 / 10;
        uint256[] memory next = new uint256[](2);
        next[0] = top / 2;
        next[1] = top + 1;
        uint256[] memory weights = new uint256[](2);
        weights[0] = 5000;
        weights[1] = 5000;
        IWeightedMath math = IWeightedMath(index.MATH());
        vm.expectRevert(abi.encodeWithSelector(SafeCast.SafeCastOverflowedUintDowncast.selector, 96, top + 1));
        math.settlement(4 hours, 1e18, 1e18, units, next, weights, 0);
    }

    /// @dev R14 and XA-27: nobody is paid for an empty index, and nobody moves its units for nothing either. Without
    ///      shares a fill has nothing to trade, so the units a first minter deposits are the ones the creator set.
    function test_R14_XA27_anEmptyIndexDoesNotRebalance() public {
        vm.prank(creator);
        WeightedHub empty = WeightedHub(factory.createIndex("Empty", "EMP", _defaultSpecs(), _params()));
        vm.warp(empty.lastRebalance() + empty.MIN_REBALANCE_INTERVAL());
        _startRebalance(empty, 0);
        (uint256 eta,) = empty.pendingRebalance();
        vm.warp(eta);
        uint256[] memory doubled = _three(2 * ETH_UNITS, 2 * BTC_UNITS, 2 * USD_UNITS);
        vm.expectRevert(IWeightedHub.NothingToRebalance.selector);
        empty.previewRebalance(doubled);
        vm.expectRevert(IWeightedHub.NothingToRebalance.selector);
        executor.execute(empty, doubled, "");
        assertEq(empty.recordedUnits(), _three(ETH_UNITS, BTC_UNITS, USD_UNITS));
    }

    /// @dev The settlement arithmetic lives in `WeightedMath`, deployed by the factory with the implementation and
    ///      fixed in it; the constants the two share are the same, which every executor reads from the hub.
    function test_theMathConstantsAreTheHubs() public view {
        IWeightedMath math = IWeightedMath(index.MATH());
        assertEq(index.MATH(), WeightedHub(factory.IMPLEMENTATION()).MATH());
        assertGt(index.MATH().code.length, 0);
        assertEq(math.MAX_TURNOVER(), index.MAX_TURNOVER());
        assertEq(math.AUCTION_DURATION(), index.AUCTION_DURATION());
        assertEq(math.MAX_GROWTH(), 1e18);
        assertEq(math.BAR_MAX(), 0.5e18);
        assertEq(math.BAR_HALF_LIFE(), 12 minutes);
        assertEq(math.AUCTION_DURATION(), 20 * math.BAR_HALF_LIFE(), "twenty halvings");
    }

    function test_previewMatchesTheFill() public {
        _open(0, 0);
        uint256[] memory fill = _onWeights(index, _market(2345, 71_234, 1));
        _warpToFirstFill(index, fill);
        (uint256 bar, int256 gain, uint256[] memory out, uint256[] memory in_) = index.previewRebalance(fill);
        assertEq(bar, index.currentBar());
        vm.expectEmit(address(index));
        emit IWeightedHub.Rebalanced(1, 1, address(executor), bar, gain, fill, out, in_);
        executor.execute(index, fill, "");
        assertEq(executor.lastAmountsOut(), out);
        assertEq(executor.lastAmountsIn(), in_);
        assertEq(index.recordedUnits(), fill);
    }

    /// @dev A fill names one unit count per component: fewer or more is refused, in the preview and in the fill.
    function test_aFillNamesEveryComponent() public {
        _open(0, _midpoint());
        uint256[] memory two = new uint256[](2);
        (two[0], two[1]) = (ETH_UNITS, BTC_UNITS);
        vm.expectRevert(IXindexErrors.LengthMismatch.selector);
        index.previewRebalance(two);
        vm.expectRevert(IXindexErrors.LengthMismatch.selector);
        executor.execute(index, two, "");
        uint256[] memory four = new uint256[](4);
        vm.expectRevert(IXindexErrors.LengthMismatch.selector);
        executor.execute(index, four, "");
    }

    function test_executorDataPassesThrough() public {
        _open(0, _midpoint());
        executor.execute(index, _fair(), "hello");
        assertEq(executor.lastData(), "hello");
    }

    // ---------------------------------------------------------------------
    // Keep mask
    // ---------------------------------------------------------------------

    /// @dev A kept component is not read and not moved; the others trade among themselves. An executor needs no mask
    ///      to leave a component alone: naming its current units does it, and that component is not read either, so a
    ///      fill works around one whose `balanceOf` reverts.
    function test_R08_DA14_RT01_aComponentLeftAloneIsNotRead() public {
        MockPausableToken frozen = new MockPausableToken("Frozen", "FRZ", 18);
        _list(address(frozen));
        IWeightedIndexFactory.ComponentSpec[] memory specs = new IWeightedIndexFactory.ComponentSpec[](3);
        specs[0] = _spec(address(eth), 5000, ETH_UNITS);
        specs[1] = _spec(address(btc), 3000, BTC_UNITS);
        specs[2] = _spec(address(frozen), 2000, 20e18);
        vm.prank(creator);
        WeightedHub three = WeightedHub(factory.createIndex("Three", "THR", specs, _params()));
        _issue(three, alice, SHARES);
        frozen.setReadsBroken(true);

        vm.warp(three.lastRebalance() + three.MIN_REBALANCE_INTERVAL());
        _startRebalanceAs(guardian, three, 4);
        (uint256 eta,) = three.pendingRebalance();
        vm.warp(eta + three.AUCTION_DURATION() / 2);

        // ETH at $2,400: ETH $60 and BTC $30 share $90 at 5:3, so ETH 56.25 / 2,400 and BTC 33.75 / 60,000.
        uint256[] memory fill = _three(0.0234375e18, 0.0005625e8, 20e18);
        uint256 snapshot = vm.snapshotState();
        executor.execute(three, fill, "");
        assertEq(three.recordedUnits(), fill);
        assertEq(three.recordedUnits()[2], 20e18, "untouched");

        // The kept component may not move, by a raw unit either way.
        vm.revertToState(snapshot);
        fill[2] = 20e18 + 1;
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.LegOutOfBounds.selector, 2, 20e18 + 1, 20e18, 20e18));
        executor.execute(three, fill, "");
        fill[2] = 20e18 - 1;
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.LegOutOfBounds.selector, 2, 20e18 - 1, 20e18, 20e18));
        executor.execute(three, fill, "");

        // Without a mask: the owner's rebalance, at once, and an executor that names the frozen component's own units.
        vm.prank(guardian);
        three.cancelRebalance();
        _startRebalanceAs(owner, three, 0);
        (eta,) = three.pendingRebalance();
        vm.warp(eta + three.AUCTION_DURATION() / 2);
        fill[2] = 20e18;
        executor.execute(three, fill, "");
        assertEq(three.recordedUnits(), fill);
    }

    // ---------------------------------------------------------------------
    // Executors
    // ---------------------------------------------------------------------

    function test_R10_aShortDeliveryReverts() public {
        _open(0, _midpoint());
        executor.setMode(MockWeightedExecutor.Mode.Short);
        executor.setShortComponent(2);
        uint256[] memory fair = _fair();
        uint256 required = 22.5e6 * 100;
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedHub.RebalanceUnderfunded.selector, address(usd), required - 1, required)
        );
        executor.execute(index, fair, "");
    }

    /// @dev Surplus the index already held stays with the holders: an executor cannot deliver that much less.
    function test_R21_XA28_aDonationDoesNotPayForTheFill() public {
        _open(0, _midpoint());
        usd.mint(address(index), 5e6);
        executor.setMode(MockWeightedExecutor.Mode.Short);
        executor.setShortComponent(2);
        uint256[] memory fair = _fair();
        uint256 required = 22.5e6 * 100 + 5e6;
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedHub.RebalanceUnderfunded.selector, address(usd), required - 1, required)
        );
        executor.execute(index, fair, "");
    }

    function test_VR03_aNoopExecutorReverts() public {
        _open(0, _midpoint());
        executor.setMode(MockWeightedExecutor.Mode.Noop);
        uint256[] memory fair = _fair();
        vm.expectRevert(
            abi.encodeWithSelector(
                IWeightedHub.RebalanceUnderfunded.selector, address(btc), BTC_UNITS * 100, 0.0005625e8 * 100
            )
        );
        executor.execute(index, fair, "");
    }

    function test_DA13_theBoundedFill() public {
        _open(0, _midpoint());
        uint256[] memory fair = _fair();
        uint256[] memory bounds = new uint256[](2);
        vm.expectRevert(IXindexErrors.LengthMismatch.selector);
        executor.executeBounded(index, fair, "", bounds);

        bounds = new uint256[](3);
        bounds[1] = 0.0000625e8 * 100;
        bounds[2] = 2.5e6 * 100 - 1;
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedHub.RebalanceMovedOn.selector, address(usd), 2.5e6 * 100, bounds[2])
        );
        executor.executeBounded(index, fair, "", bounds);

        bounds[2] = 2.5e6 * 100;
        executor.executeBounded(index, fair, "", bounds);
        assertEq(index.rebalanceNonce(), 1);
    }

    /// @dev DA-13: issue stays open through the auction, and a fill's amounts follow the supply of its own block. A
    ///      mint that lands first enlarges what the executor owes; the bounded fill refuses rather than pay it.
    function test_DA13_aMintBeforeTheFillMovesItPastTheBound() public {
        _open(0, _midpoint());
        uint256[] memory fair = _fair();
        (,,, uint256[] memory bounds) = index.previewRebalance(fair);
        _issue(index, stranger, 1e18);
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedHub.RebalanceMovedOn.selector, address(btc), 0.0000625e8 * 101, bounds[1])
        );
        executor.executeBounded(index, fair, "", bounds);
        executor.execute(index, fair, "");
        assertEq(executor.lastAmountsIn()[2], 2.5e6 * 101, "the unbounded fill settles at the supply it finds");
    }

    function test_R11_everyEntryPointIsGuardedDuringTheCallback() public {
        _open(0, _midpoint());
        executor.setMode(MockWeightedExecutor.Mode.Reentrant);
        executor.execute(index, _fair(), "");
        bytes[] memory errors = executor.reentryErrors();
        assertEq(errors.length, 12, "every entry point that mints, burns, pays, accrues or rebalances (XS-18)");
        for (uint256 i = 0; i < errors.length; ++i) {
            assertEq(errors[i], abi.encodeWithSelector(ReentrancyGuard.ReentrancyGuardReentrantCall.selector));
        }
        assertEq(index.rebalanceNonce(), 1);
    }

    /// @dev Tether Gold blocks only its sender. Once it blocks the index, the index's XAUT cannot leave, yet an executor
    ///      can still deliver more of it. A fill that grows that leg would move good legs into a leg no holder can take
    ///      out, so it reverts; the executor leaves the leg alone, or the guardian keeps it (RX-12).
    function test_RX12_aFillCannotBuyALegTheIndexCannotSend() public {
        MockSenderBlockToken gold = new MockSenderBlockToken(owner);
        _list(address(gold));
        IWeightedIndexFactory.ComponentSpec[] memory specs = new IWeightedIndexFactory.ComponentSpec[](3);
        specs[0] = _spec(address(eth), 5000, ETH_UNITS);
        specs[1] = _spec(address(btc), 3000, BTC_UNITS);
        specs[2] = _spec(address(gold), 2000, 20e18);
        vm.prank(creator);
        WeightedHub three = WeightedHub(factory.createIndex("Gold", "GLD", specs, _params()));
        _issue(three, alice, SHARES);
        gold.addBlackList(address(three));

        vm.warp(three.lastRebalance() + three.MIN_REBALANCE_INTERVAL());
        _startRebalance(three, 0);
        (uint256 eta,) = three.pendingRebalance();
        vm.warp(eta + three.AUCTION_DURATION() / 2);
        // ETH at $2,200 and gold at 90 cents: the fair fill sells ETH and buys BTC and gold.
        uint256[] memory prices = new uint256[](3);
        (prices[0], prices[1], prices[2]) = (22_000, 600_000e10, 9);
        uint256[] memory fill = _onWeights(three, prices);
        assertGt(fill[2], 20e18, "gold is bought");
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.CannotSendOut.selector, address(gold)));
        executor.execute(three, fill, "");

        // Unblocked, the same fill settles.
        gold.removeBlackList(address(three));
        executor.execute(three, fill, "");
        assertEq(three.rebalanceNonce(), 1);
    }

    /// @dev The probe reads the balance again after its transfer. A token whose transfer to oneself answers true but
    ///      loses the unit would otherwise pass as a leg the index can send (RX-12, RB-2). Sold, the leg leaves as any
    ///      other. An issue runs the same probe on what it is paid, so the token starts losing only once the index
    ///      holds it.
    function test_RB2_RX12_theProbeReadsTheBalanceAfterItsTransfer() public {
        MockSelfLosingToken losing = new MockSelfLosingToken();
        _list(address(losing));
        IWeightedIndexFactory.ComponentSpec[] memory specs = new IWeightedIndexFactory.ComponentSpec[](2);
        specs[0] = _spec(address(eth), 5000, ETH_UNITS);
        specs[1] = _spec(address(losing), 5000, 50e18);
        WeightedHub two = _create(specs);
        losing.setLosing(false);
        _issue(two, alice, SHARES);
        losing.setLosing(true);

        vm.warp(two.lastRebalance() + two.MIN_REBALANCE_INTERVAL());
        _startRebalance(two, 0);
        (uint256 eta,) = two.pendingRebalance();
        vm.warp(eta + two.AUCTION_DURATION() / 2);
        uint256[] memory prices = new uint256[](2);
        (prices[0], prices[1]) = (2500, 1); // ETH shrinks, so the fill buys the losing leg
        uint256[] memory fill = _onWeights(two, prices);
        assertGt(fill[1], 50e18);
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.CannotSendOut.selector, address(losing)));
        executor.execute(two, fill, "");

        prices[0] = 1500; // ETH grows, so the fill sells the losing leg
        fill = _onWeights(two, prices);
        assertLt(fill[1], 50e18);
        executor.execute(two, fill, "");
        assertEq(two.rebalanceNonce(), 1);
    }

    /// @dev RW-8: issue took a deposit the index could not send out again. A token that blocks only its sender lets
    ///      a transfer into a blocked index succeed, so a minter's basket went in and no holder could take it out.
    ///      Issue now sends itself one raw unit of each component as it arrives, as a fill does for a leg it buys
    ///      (RX-12): the mint reverts with the token named and the minter keeps the whole basket. Unblocked, the same
    ///      mint goes through.
    function test_RW8_anIssueCannotDepositALegTheIndexCannotSend() public {
        MockSenderBlockToken gold = new MockSenderBlockToken(owner);
        _list(address(gold));
        IWeightedIndexFactory.ComponentSpec[] memory specs = new IWeightedIndexFactory.ComponentSpec[](3);
        specs[0] = _spec(address(eth), 5000, ETH_UNITS);
        specs[1] = _spec(address(btc), 3000, BTC_UNITS);
        specs[2] = _spec(address(gold), 2000, 20e18);
        vm.prank(creator);
        WeightedHub three = WeightedHub(factory.createIndex("Gold", "GLD", specs, _params()));
        _issue(three, alice, SHARES);
        gold.addBlackList(address(three));

        uint256[] memory basket = _fund(three, stranger, 1e18);
        assertEq(basket, _three(ETH_UNITS, BTC_UNITS, 20e18));
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.CannotSendOut.selector, address(gold)));
        vm.prank(stranger);
        three.issue(1e18, stranger);
        assertEq(eth.balanceOf(stranger), ETH_UNITS, "the minter keeps the legs that had already arrived");
        assertEq(btc.balanceOf(stranger), BTC_UNITS);
        assertEq(gold.balanceOf(stranger), 20e18, "and the gold that would have been trapped");
        assertEq(three.totalSupply(), SHARES, "no share was minted");

        // Unblocked, the same mint goes through.
        gold.removeBlackList(address(three));
        vm.prank(stranger);
        three.issue(1e18, stranger);
        assertEq(three.balanceOf(stranger), 1e18);
        assertEq(gold.balanceOf(address(three)), 20e18 * 101);

        // The probe reads the balance again, at an issue as at a fill (RB-2): a token that answers true and loses
        // the unit is refused at the first mint, so an index never comes to hold it while it loses. It is this
        // index's first leg, where the gold was the other's last: every leg is probed as it arrives.
        MockSelfLosingToken losing = new MockSelfLosingToken();
        _list(address(losing));
        specs = _defaultSpecs();
        specs[0] = _spec(address(losing), 5000, 50e18);
        WeightedHub lossy = _create(specs);
        basket = _fund(lossy, stranger, 1e18);
        assertEq(basket, _three(50e18, BTC_UNITS, USD_UNITS));
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.CannotSendOut.selector, address(losing)));
        vm.prank(stranger);
        lossy.issue(1e18, stranger);
        assertEq(losing.balanceOf(stranger), 50e18, "and the minter keeps it");
        assertEq(lossy.totalSupply(), 0, "the index stays empty");
    }

    // ---------------------------------------------------------------------
    // The backing post-check and each leg's rounding, carried from v4's hub
    // ---------------------------------------------------------------------

    /// @dev CR-I30: the post-check reads again every leg that moved. A raw unit of a bought component clawed from the
    ///      index before the fill leaves it a unit short of the backing it owes, whatever the executor delivers.
    function test_CRI30_aSettlementStillDemandsTheBackingItOwes() public {
        _open(0, _midpoint());
        uint256[] memory fair = _fair();
        (,,, uint256[] memory in_) = index.previewRebalance(fair);
        assertGt(in_[1], 0, "BTC is bought");
        btc.burn(address(index), 1); // the issuer's clawback
        uint256 required = SHARES * fair[1] / WAD;
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedHub.RebalanceUnderfunded.selector, address(btc), required - 1, required)
        );
        executor.execute(index, fair, "");
    }

    /// @dev CR-I30 and VR-06: the `+ totalClaims` in the backing term. With a claim open on the bought component, a
    ///      clawed unit there is caught only if the claim is counted.
    function test_VR06_CRI30_theBackingTermCountsOpenClaims() public {
        vm.prank(alice);
        index.redeemSkipping(1e18, alice, 1 << 1); // leaves a token's BTC in the index as alice's claim
        assertEq(index.totalClaims(address(btc)), BTC_UNITS);
        _open(0, _midpoint());
        uint256[] memory fair = _fair();
        (,,, uint256[] memory in_) = index.previewRebalance(fair);
        assertGt(in_[1], 0);
        btc.burn(address(index), 1);
        uint256 required = index.totalSupply() * fair[1] / WAD + index.totalClaims(address(btc));
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedHub.RebalanceUnderfunded.selector, address(btc), required - 1, required)
        );
        executor.execute(index, fair, "");
    }

    /// @dev CR-I30, the sold legs: the post-check reads again a leg the index only sold.
    function test_CRI30_aSoldLegIsCheckedAgainAfterTheCallback() public {
        _open(0, _midpoint());
        uint256[] memory fair = _fair();
        (,, uint256[] memory out, uint256[] memory in_) = index.previewRebalance(fair);
        assertGt(out[0], 0, "ETH is sold");
        assertEq(in_[0], 0, "and receives nothing");
        uint256 required = SHARES * fair[0] / WAD;
        ClawingExecutor clawing = new ClawingExecutor(0);
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedHub.RebalanceUnderfunded.selector, address(eth), required - 1, required)
        );
        clawing.execute(index, fair);
    }

    /// @dev RT-12 and SA-07. On a supply under one index token a leg's change in backing is a fraction of a raw unit. As
    ///      a difference of floored backings a shrinking leg released its whole raw unit while no growing leg asked for
    ///      one, so an executor that delivered nothing was paid. Each leg rounds its own change the holders' way:
    ///      nothing leaves, and each growing leg asks for its raw unit, which an empty executor cannot deliver.
    ///      An index under one whole share now does not rebalance at all: a fill there cost a few wei whatever units
    ///      it named. So nobody is paid, the honest executor included, and the units stay. The per-leg rounding is
    ///      still replayed against the exact model at every supply that settles (`WeightedMath.vectors.t.sol`).
    function test_RT12_SA07_anEmptyExecutorIsPaidNothingOnASubTokenSupply() public {
        vm.prank(creator);
        WeightedHub dust = WeightedHub(factory.createIndex("Dust", "DUST", _defaultSpecs(), _params()));
        // Forty wei of shares: exactly one raw unit of ETH, and one of BTC and USD, rounded up. A tenth of the ETH
        // leaves, which as a difference of floored backings, 1 - 0, was the whole raw unit.
        _issue(dust, alice, 40);
        assertEq(eth.balanceOf(address(dust)), 1);
        vm.warp(dust.lastRebalance() + dust.MIN_REBALANCE_INTERVAL());
        _startRebalance(dust, 0);
        (uint256 eta,) = dust.pendingRebalance();
        vm.warp(eta + 2 hours);

        uint256[] memory fair = _three(0.0225e18, 0.0005625e8, 22.5e6);
        vm.expectRevert(IWeightedHub.NothingToRebalance.selector);
        dust.previewRebalance(fair);

        executor.setMode(MockWeightedExecutor.Mode.Noop);
        vm.expectRevert(IWeightedHub.NothingToRebalance.selector);
        executor.execute(dust, fair, "");
        executor.setMode(MockWeightedExecutor.Mode.Honest);
        vm.expectRevert(IWeightedHub.NothingToRebalance.selector);
        executor.execute(dust, fair, "");
        assertEq(eth.balanceOf(address(executor)), 0, "an honest executor is paid nothing either");
        assertEq(eth.balanceOf(address(dust)), 1, "and the index keeps its raw unit");
        assertEq(dust.rebalanceNonce(), 0, "the units stay");
    }

    /// @dev RW-1: the settlement refused only a supply of zero. A fill's gain never sees the supply, so on a few wei
    ///      of shares it moved the index's units, what every share minted afterwards is backed by, for a few wei of
    ///      tokens. The floor is one whole share. One wei under it the preview and the fill both refuse and the units
    ///      stay; at exactly one share the same fill settles, and each leg moves by its whole change in units.
    function test_RW1_oneWholeShareIsTheLeastSupplyThatRebalances() public {
        vm.prank(creator);
        WeightedHub small = WeightedHub(factory.createIndex("Small", "SML", _defaultSpecs(), _params()));
        _issue(small, alice, 1e18 - 1);
        vm.warp(small.lastRebalance() + small.MIN_REBALANCE_INTERVAL());
        _startRebalance(small, 0);
        (uint256 eta,) = small.pendingRebalance();
        vm.warp(eta + _midpoint());

        uint256[] memory fair = _onWeights(small, _market(2500, BTC_PRICE, USD_PRICE));
        vm.expectRevert(IWeightedHub.NothingToRebalance.selector);
        small.previewRebalance(fair);
        vm.expectRevert(IWeightedHub.NothingToRebalance.selector);
        executor.execute(small, fair, "");
        assertEq(small.recordedUnits(), _three(ETH_UNITS, BTC_UNITS, USD_UNITS), "the units stay");
        assertEq(small.rebalanceNonce(), 0);

        // The share's last wei, in the same second of the same auction.
        _issue(small, alice, 1);
        assertEq(small.totalSupply(), 1e18);
        uint256 btcHeld = btc.balanceOf(address(small));
        uint256 usdHeld = usd.balanceOf(address(small));
        (,, uint256[] memory out, uint256[] memory in_) = small.previewRebalance(fair);
        assertEq(out, _three(ETH_UNITS - fair[0], 0, 0), "on one share an amount is the leg's change in units");
        assertEq(in_, _three(0, fair[1] - BTC_UNITS, fair[2] - USD_UNITS));
        executor.execute(small, fair, "");
        assertEq(small.recordedUnits(), fair);
        assertEq(small.rebalanceNonce(), 1);
        assertEq(eth.balanceOf(address(executor)), 0.0025e18, "the executor is paid a tenth of the share's ETH");
        assertEq(btc.balanceOf(address(small)), btcHeld + 0.0000625e8, "and pays an eighth more BTC and USD in full");
        assertEq(usd.balanceOf(address(small)), usdHeld + 2.5e6);
    }

    // ---------------------------------------------------------------------
    // What a fill can take
    // ---------------------------------------------------------------------

    /// @dev R04, without a price in the contract. The index starts on its weights at the market's prices. Whatever
    ///      units an executor names, at any second of the auction, a fill the index accepts leaves it worth more at
    ///      those prices than it was: on its weights there is nothing to take, and nobody had to tell the index what
    ///      the prices are.
    function testFuzz_R04_onItsWeightsNoFillTakesValue(
        uint256 ethUnits,
        uint256 btcUnits,
        uint256 usdUnits,
        uint256 into
    ) public {
        uint256[] memory fill = _three(
            bound(ethUnits, 0.02e18, 2 * ETH_UNITS),
            bound(btcUnits, 0.0004e8, 2 * BTC_UNITS),
            bound(usdUnits, 16e6, 2 * USD_UNITS)
        );
        _open(0, bound(into, 0, index.AUCTION_DURATION()));
        uint256[] memory prices = _market(ETH_PRICE, BTC_PRICE, USD_PRICE);
        uint256 worth = _value(index.recordedUnits(), prices);
        try index.previewRebalance(fill) returns (uint256 bar, int256 gain, uint256[] memory, uint256[] memory) {
            assertGe(gain, int256(bar));
            assertGt(_value(fill, prices), worth, "an accepted fill adds value on the weights");
            executor.execute(index, fill, "");
        } catch (bytes memory err) {
            assertEq(bytes4(err), IWeightedHub.GainBelowBar.selector, "inside the caps, only the bar refuses");
        }
    }

    /// @dev V5-M2 and RX-15: whatever units an executor names, an accepted fill sends out at most a fifth of what the
    ///      index holds of each component, and at most doubles one.
    function testFuzz_V5M2_noFillTakesMoreThanAFifthOfALeg(uint256 ethUnits, uint256 btcUnits, uint256 usdUnits)
        public
    {
        uint256[] memory fill = _three(
            bound(ethUnits, 1, 4 * ETH_UNITS), bound(btcUnits, 1, 4 * BTC_UNITS), bound(usdUnits, 1, 4 * USD_UNITS)
        );
        _open(0, index.AUCTION_DURATION());
        uint256[3] memory held =
            [eth.balanceOf(address(index)), btc.balanceOf(address(index)), usd.balanceOf(address(index))];
        try index.previewRebalance(fill) returns (uint256, int256, uint256[] memory out, uint256[] memory) {
            for (uint256 i = 0; i < 3; ++i) {
                assertLe(out[i] * 5, held[i], "at most a fifth of the leg");
            }
            assertLe(fill[0], 2 * ETH_UNITS);
            assertLe(fill[1], 2 * BTC_UNITS);
            assertLe(fill[2], 2 * USD_UNITS);
        } catch (bytes memory err) {
            bytes4 selector = bytes4(err);
            assertTrue(
                selector == IWeightedHub.LegOutOfBounds.selector || selector == IWeightedHub.GainBelowBar.selector,
                "a fill is refused for a cap or for the bar"
            );
        }
    }

    /// @dev What a lone executor can keep. With ETH at $2,500 the index sits 0.62% from its weights. At the auction's
    ///      last second, with nobody bidding against it, an executor names the fair ETH and as little BTC and USD as
    ///      still clears the bar: it keeps 0.6166% of the index's value at the market's prices, and no more. That
    ///      distance is the whole of what competition returns to the holders, and the most its absence costs them.
    function test_aLoneExecutorKeepsAtMostTheDistanceFromTheWeights() public {
        _open(0, index.AUCTION_DURATION());
        uint256[] memory prices = _market(2500, BTC_PRICE, USD_PRICE);
        uint256 worth = _value(index.recordedUnits(), prices);

        uint256[] memory greedy = _three(0.0225e18, 55_556, 22_222_762);
        (uint256 bar, int256 gain,,) = index.previewRebalance(greedy);
        assertEq(bar, BAR_FLOOR);
        assertEq(gain, 485_064_338_774, "just over the bar");
        greedy[1] -= 1;
        vm.expectPartialRevert(IWeightedHub.GainBelowBar.selector);
        index.previewRebalance(greedy);
        greedy[1] += 1;
        greedy[2] -= 2;
        vm.expectPartialRevert(IWeightedHub.GainBelowBar.selector);
        index.previewRebalance(greedy);
        greedy[2] += 2;

        executor.execute(index, greedy, "");
        uint256 left = _value(index.recordedUnits(), prices);
        assertApproxEqAbs((worth - left) * 1e6 / worth, 6165, 1, "0.6166% of the index, the distance from its weights");
    }

    /// @dev Fair fills through a price path land on the weights each time rather than drift from them.
    function test_repeatedFillsFollowThePrices() public {
        uint256[5] memory path = [uint256(2400), 1900, 2300, 2000, 2200];
        for (uint256 k = 0; k < path.length; ++k) {
            _open(0, _midpoint());
            executor.execute(index, _onWeights(index, _market(path[k], BTC_PRICE, USD_PRICE)), "");
        }
        uint256[] memory units = _units();
        uint256[] memory prices = _market(path[4], BTC_PRICE, USD_PRICE);
        assertApproxEqRel(units[0] * prices[0] * 2, _value(units, prices), 1e14);
        assertEq(index.rebalanceNonce(), 5);
    }

    // ---------------------------------------------------------------------
    // Gas
    // ---------------------------------------------------------------------

    /// @dev EIP-7825's cap on a transaction's gas.
    uint256 constant TX_GAS_CAP = 1 << 24;

    /// @dev Every hub path at MAX_COMPONENTS, two hundred, fits EIP-7825's 2^24 cap, each measured as the transaction
    ///      Foundry makes of the call, with every account it touches cold. Creation is the nearest to the cap, about
    ///      13.3M: it compares every pair of components, so it grows with the square of the count and is what bounds
    ///      MAX_COMPONENTS; no path may pass five sixths of the cap, so that a token that transfers dearer than
    ///      MockERC20, or a repricing of gas, does not shut a path on an index that already exists. The settlement is
    ///      measured with an executor that already holds the tokens, so its figure is the hub's own work and the
    ///      transfers: a fill that swaps that many legs does not fit, so an atomic fill that wide needs an executor
    ///      that holds the tokens.
    function test_theMostComponentsFitOneTransaction() public {
        uint256 n = factory.MAX_COMPONENTS();
        assertEq(n, 200);
        IWeightedIndexFactory.ComponentSpec[] memory specs = new IWeightedIndexFactory.ComponentSpec[](n);
        address[] memory tokens = new address[](n);
        uint256[] memory prices = new uint256[](n);
        for (uint256 i = 0; i < n; ++i) {
            MockERC20 token = new MockERC20("T", "T", 18);
            tokens[i] = address(token);
            _list(address(token));
            specs[i] = _spec(address(token), 10_000 / n, 1e18);
            prices[i] = i % 2 == 0 ? 110 : 90;
        }

        _coolAll(tokens, address(0));
        uint256 before = gasleft();
        vm.prank(creator);
        WeightedHub wide = WeightedHub(factory.createIndex("Wide", "WIDE", specs, _params()));
        _fits("createIndex", before - gasleft());

        uint256 shares = 2e18;
        uint256[] memory amounts = wide.previewIssue(shares);
        vm.startPrank(alice);
        for (uint256 i = 0; i < n; ++i) {
            MockERC20(tokens[i]).mint(alice, amounts[i]);
            MockERC20(tokens[i]).approve(address(wide), amounts[i]);
        }
        vm.stopPrank();
        _coolAll(tokens, address(wide));
        before = gasleft();
        vm.prank(alice);
        wide.issue(shares, alice);
        _fits("issue", before - gasleft());

        vm.warp(wide.lastRebalance() + wide.MIN_REBALANCE_INTERVAL());
        {
            // The dearest start: the guardian's, with a quote, which stores a price per component. The fill below then
            // reads them back and is checked against them, so both are measured at their worst.
            _coolAll(tokens, address(wide));
            vm.prank(guardian);
            before = gasleft();
            wide.startRebalance(0, prices, 0.01e18);
            _fits("startRebalance with a quote", before - gasleft());
        }

        (uint256 eta,) = wide.pendingRebalance();
        vm.warp(eta + wide.AUCTION_DURATION() / 2);
        uint256[] memory fill = _onWeights(wide, prices);
        HoldingExecutor holder = new HoldingExecutor();
        for (uint256 i = 0; i < n; ++i) {
            MockERC20(tokens[i]).mint(address(holder), shares);
        }
        _coolAll(tokens, address(wide));
        vm.cool(wide.MATH());
        vm.cool(address(holder));
        before = gasleft();
        holder.execute(wide, fill);
        _fits("executeRebalance", before - gasleft());
        assertEq(wide.rebalanceNonce(), 1);

        _coolAll(tokens, address(wide));
        before = gasleft();
        vm.prank(alice);
        wide.redeem(1e18, alice);
        _fits("redeem", before - gasleft());

        uint256 everyComponent = (1 << n) - 1;
        _coolAll(tokens, address(wide));
        before = gasleft();
        vm.prank(alice);
        wide.redeemSkipping(1e18, alice, everyComponent);
        _fits("redeemSkipping, every component skipped", before - gasleft());
        assertEq(wide.totalSupply(), 0);

        uint256 owed = wide.claimOf(alice, tokens[0]);
        uint256 held = MockERC20(tokens[0]).balanceOf(alice);
        assertGt(owed, 0);
        _coolAll(tokens, address(wide));
        before = gasleft();
        vm.prank(alice);
        wide.claim(tokens[0], alice);
        _fits("claim", before - gasleft());
        assertEq(MockERC20(tokens[0]).balanceOf(alice), held + owed);
    }

    /// @dev Marks the components, the factory, its implementation and `hub` cold, as a transaction of its own finds them.
    function _coolAll(address[] memory tokens, address hub) private {
        for (uint256 i = 0; i < tokens.length; ++i) {
            vm.cool(tokens[i]);
        }
        vm.cool(address(factory));
        vm.cool(factory.IMPLEMENTATION());
        if (hub != address(0)) vm.cool(hub);
    }

    function _fits(string memory path, uint256 used) private {
        emit log_named_uint(path, used);
        assertLt(used, TX_GAS_CAP * 5 / 6, path);
    }

    // ---------------------------------------------------------------------
    // XS-3: a keep-mask fill restarts only MIN_REBALANCE_INTERVAL for a rebalance without a mask
    // ---------------------------------------------------------------------

    /// @dev A quarterly index of three legs, BTC at 9,998 bps and two slivers, a million whole shares: a guardian's
    ///      keep-mask fill of the two slivers trades about $25 of a $100M index.
    function _xs3Index() internal returns (WeightedHub quarterly, uint256 interval) {
        interval = factory.MAX_REBALANCE_INTERVAL();
        IWeightedIndexFactory.ComponentSpec[] memory specs = new IWeightedIndexFactory.ComponentSpec[](3);
        specs[0] = _spec(address(btc), 9998, 166_633);
        specs[1] = _spec(address(eth), 1, 5e12);
        specs[2] = _spec(address(usd), 1, 10_000);
        IWeightedIndexFactory.IndexParams memory params = _params();
        params.rebalanceInterval = SafeCast.toUint32(interval);
        quarterly = _create(specs, params);
        _issue(quarterly, alice, 1_000_000e18);
    }

    /// @dev The guardian keeps BTC and its executor fills the two slivers, doubling both, at the auction's last
    ///      second: two basis points of weight gain too little for any earlier bar. Returns the fill's time.
    function _xs3SliverFill(WeightedHub quarterly, uint256 interval) internal returns (uint256 fillTime) {
        vm.warp(quarterly.lastRebalance() + interval);
        _startRebalanceAs(guardian, quarterly, 1);
        (uint256 eta,) = quarterly.pendingRebalance();
        vm.warp(eta + quarterly.AUCTION_DURATION());
        executor.execute(quarterly, _three(166_633, 2 * 5e12, 2 * 10_000), "");
        fillTime = block.timestamp;
        assertEq(quarterly.lastRebalance(), fillTime);
    }

    /// @dev After a sliver fill behind a keep mask the owner or guardian may start again MIN_REBALANCE_INTERVAL later,
    ///      not the index's 91 days, and not a second before, so the stall outlasts a guardian's replacement by at
    ///      most that week, as documented. Strangers start nothing at any time.
    function test_XS3_aKeepMaskFillRestartsOnlyTheMinimumInterval() public {
        (WeightedHub quarterly, uint256 interval) = _xs3Index();
        uint256 fillTime = _xs3SliverFill(quarterly, interval);
        uint256 earliest = fillTime + quarterly.MIN_REBALANCE_INTERVAL();
        assertEq(quarterly.earliestRebalance(), earliest);

        vm.warp(earliest - 1);
        assertFalse(quarterly.canStartRebalance());
        _startRebalanceExpecting(
            abi.encodeWithSelector(IWeightedHub.RebalanceTooSoon.selector, earliest), owner, quarterly, 0
        );

        vm.warp(earliest);
        assertTrue(quarterly.canStartRebalance(), "a week after the sliver, not a quarter");
        _startRebalanceExpecting(
            abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, stranger), stranger, quarterly, 0
        );
        _startRebalanceAs(owner, quarterly, 0);
        (uint256 eta, uint256 keepMask) = quarterly.pendingRebalance();
        assertEq(eta, earliest + quarterly.REBALANCE_DELAY());
        assertEq(keepMask, 0);
    }

    /// @dev The index's own interval is the wait before its first rebalance alone. A sliver filled at an auction's
    ///      last second without a mask restarts MIN_REBALANCE_INTERVAL as a masked one does, so it holds a quarterly
    ///      index off its weights for a week, not a quarter. Either role starts again then, with or without a mask,
    ///      and not a second before.
    function test_theOwnerOrGuardianRestartsAWeekAfterAnyFill() public {
        (WeightedHub quarterly, uint256 interval) = _xs3Index();
        // The guardian's start, and a sliver filled without a mask at the auction's last second.
        vm.warp(quarterly.lastRebalance() + interval);
        _startRebalanceAs(guardian, quarterly, 0);
        (uint256 eta,) = quarterly.pendingRebalance();
        vm.warp(eta + quarterly.AUCTION_DURATION());
        executor.execute(quarterly, _three(166_633, 2 * 5e12, 2 * 10_000), "");
        uint256 fillTime = block.timestamp;
        uint256 earliest = fillTime + quarterly.MIN_REBALANCE_INTERVAL();
        assertEq(quarterly.earliestRebalance(), earliest, "a week, not the quarter");

        address[2] memory roles = [owner, guardian];
        vm.warp(earliest - 1);
        assertFalse(quarterly.canStartRebalance());
        for (uint256 i = 0; i < roles.length; ++i) {
            _startRebalanceExpecting(
                abi.encodeWithSelector(IWeightedHub.RebalanceTooSoon.selector, earliest), roles[i], quarterly, 0
            );
        }

        // Each role starts, a week after the sliver: the guardian without a mask, the owner with one.
        vm.warp(earliest);
        assertTrue(quarterly.canStartRebalance());
        _startRebalanceAs(guardian, quarterly, 0);
        (eta,) = quarterly.pendingRebalance();
        assertEq(eta, earliest + quarterly.REBALANCE_DELAY());
        vm.prank(guardian);
        quarterly.cancelRebalance();
        _startRebalanceAs(owner, quarterly, 1);
        (, uint256 keepMask) = quarterly.pendingRebalance();
        assertEq(keepMask, 1);
    }

    /// @dev A pause of minting stops an issue and nothing else: while the guardian
    ///      holds it, a holder still redeems, skips a component and collects its claim, shares still transfer, the
    ///      fee still accrues, and a rebalance still starts and fills. Only an issue reads the pause.
    function test_aPauseStopsIssuesAndNoExitNorARebalance() public {
        _fund(index, stranger, 2e18);
        vm.prank(guardian);
        factory.pauseMinting(address(index));
        assertTrue(factory.mintingPaused(address(index)));

        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.NotAllowedMinter.selector, stranger));
        index.issue(1e18, stranger);
        assertEq(index.totalSupply(), SHARES, "nothing was issued");

        // Every way out, and every other thing an index does, goes on.
        uint256[] memory out = index.previewRedeem(10e18);
        vm.prank(alice);
        index.redeem(10e18, alice);
        assertEq(eth.balanceOf(alice), out[0], "a redeem pays the basket");
        vm.prank(alice);
        index.redeemSkipping(10e18, alice, 1);
        uint256 owed = index.claimOf(alice, address(eth));
        assertGt(owed, 0);
        vm.prank(alice);
        index.claim(address(eth), alice);
        assertEq(eth.balanceOf(alice), out[0] + owed, "a claim is collected");
        vm.prank(alice);
        index.transfer(stranger, 1e18);
        assertEq(index.balanceOf(stranger), 1e18, "shares still move");
        index.accrueFees();

        _open(0, index.AUCTION_DURATION());
        executor.execute(index, _fair(), "");
        assertEq(index.rebalanceNonce(), 1, "a rebalance starts and fills under the pause");

        // The owner lifts it, and the same issue goes through.
        vm.prank(owner);
        factory.resumeMinting(address(index));
        _fund(index, stranger, 1e18);
        vm.prank(stranger);
        index.issue(1e18, stranger);
        assertEq(index.balanceOf(stranger), 2e18);
    }

    /// @dev RW-3: a quote that refuses every trade worth making still passes a fill that takes nothing out, and such
    ///      a sliver, filled by the role that posted the quote, settled the proposal and restarted the index's whole
    ///      interval, up to 91 days. Every fill now restarts MIN_REBALANCE_INTERVAL, so the sliver holds the index
    ///      off its weights for a week at most, which a new guardian or the owner then ends.
    function test_RW3_aSliverUnderAQuoteHoldsTheRolesOffAWeekNotAQuarter() public {
        (WeightedHub quarterly, uint256 interval) = _xs3Index();
        vm.warp(quarterly.lastRebalance() + interval);
        // No tolerance and no mask: at these prices every trade that takes anything out is refused.
        uint256[] memory prices = _three(type(uint128).max, 1, 1);
        vm.prank(guardian);
        quarterly.startRebalance(0, prices, 0);
        (uint256 eta,) = quarterly.pendingRebalance();
        vm.warp(eta + quarterly.AUCTION_DURATION());
        // The sliver: the two smallest legs doubled, nothing taken out.
        executor.execute(quarterly, _three(166_633, 2 * 5e12, 2 * 10_000), "");
        uint256 rolesEarliest = block.timestamp + quarterly.MIN_REBALANCE_INTERVAL();
        assertEq(quarterly.earliestRebalance(), rolesEarliest, "a week, not the quarter");

        vm.warp(rolesEarliest - 1);
        _startRebalanceExpecting(
            abi.encodeWithSelector(IWeightedHub.RebalanceTooSoon.selector, rolesEarliest), owner, quarterly, 0
        );
        vm.warp(rolesEarliest);
        _startRebalanceAs(owner, quarterly, 0);
        (eta,) = quarterly.pendingRebalance();
        assertEq(eta, rolesEarliest + quarterly.REBALANCE_DELAY(), "the owner reopens it a week on");
    }

    /// @dev The short restart holds for a start with a mask too, so the guardian can renew a keep around a component
    ///      that cannot move a week on, and not a second before; a fill without a mask restarts the same week.
    function test_XS3_theGuardianCanRenewAKeepAWeekOn() public {
        (WeightedHub quarterly, uint256 interval) = _xs3Index();
        uint256 fillTime = _xs3SliverFill(quarterly, interval);
        uint256 earliest = fillTime + quarterly.MIN_REBALANCE_INTERVAL();
        vm.warp(earliest - 1);
        _startRebalanceExpecting(
            abi.encodeWithSelector(IWeightedHub.RebalanceTooSoon.selector, earliest), guardian, quarterly, 1
        );
        vm.warp(earliest);
        _startRebalanceAs(guardian, quarterly, 1);
        (, uint256 keepMask) = quarterly.pendingRebalance();
        assertEq(keepMask, 1, "the keep is renewed a week on");
        vm.prank(guardian);
        quarterly.cancelRebalance();

        // A fill of every leg restarts the same week.
        _startRebalanceAs(owner, quarterly, 0);
        (uint256 eta,) = quarterly.pendingRebalance();
        vm.warp(eta);
        uint256[] memory units = quarterly.recordedUnits();
        for (uint256 i = 0; i < 3; ++i) {
            units[i] *= 2;
        }
        executor.execute(quarterly, units, "");
        uint256 next = block.timestamp + quarterly.MIN_REBALANCE_INTERVAL();
        assertEq(quarterly.earliestRebalance(), next, "a fill without a mask: the week too");
        vm.warp(next - 1);
        assertFalse(quarterly.canStartRebalance());
        vm.warp(next);
        assertTrue(quarterly.canStartRebalance());
    }
}
