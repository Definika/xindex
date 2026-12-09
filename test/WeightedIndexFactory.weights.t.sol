// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.24;

import {VmSafe} from "forge-std/Vm.sol";
import {WeightedHub} from "../src/WeightedHub.sol";
import {WeightedIndexFactory} from "../src/WeightedIndexFactory.sol";
import {IWeightedHub} from "../src/interfaces/IWeightedHub.sol";
import {IWeightedIndexFactory} from "../src/interfaces/IWeightedIndexFactory.sol";
import {IXindexErrors} from "../src/interfaces/IXindexErrors.sol";
import {WeightedTest} from "./WeightedTest.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {MockWeightedExecutor} from "./mocks/MockWeightedExecutor.sol";

/// @notice An index's weights change by its creator's proposal, after a week's notice in which holders can leave, and
///         its units follow at the next rebalance, under the roles' quote (`docs/design/changeable-weights.md`). And
///         a creation that carries its first issue fits one transaction up to a hundred and twenty-five components.
contract WeightedIndexFactoryWeightsTest is WeightedTest {
    uint256 constant SHARES = 100e18;
    /// @dev The widest index `createAndIssue` creates and issues within five sixths of EIP-7825's cap.
    uint256 constant WIDEST_FIRST_ISSUE = 125;

    WeightedHub index;
    MockWeightedExecutor executor;

    function setUp() public {
        _deploy();
        _listAll();
        index = _create(_defaultSpecs());
        _issue(index, alice, SHARES);
        executor = new MockWeightedExecutor();
    }

    function _weights(uint256 a, uint256 b, uint256 c) internal pure returns (uint256[] memory w) {
        w = new uint256[](3);
        (w[0], w[1], w[2]) = (a, b, c);
    }

    /// @dev The creator proposes new weights; nothing changes for WEIGHTS_DELAY, a week in which holders can leave; then
    ///      anyone applies them, and the next rebalance moves the units to them, under the bar and the roles' quote.
    function test_theCreatorChangesTheWeightsAfterTheNotice() public {
        uint256[] memory next = _weights(4500, 3000, 2500);
        uint256 eta = block.timestamp + factory.WEIGHTS_DELAY();
        assertEq(factory.WEIGHTS_DELAY(), 7 days);
        vm.expectEmit(address(factory));
        emit IWeightedIndexFactory.WeightsProposed(address(index), next, eta);
        vm.prank(creator);
        factory.proposeWeights(address(index), next);
        (uint256[] memory pending, uint256 pendingEta) = factory.pendingWeights(address(index));
        assertEq(pending, next);
        assertEq(pendingEta, eta);
        assertEq(index.componentWeights(), _weights(5000, 3000, 2000), "nothing changes during the notice");

        vm.warp(eta - 1);
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.WeightsNotReady.selector, address(index), eta));
        factory.executeWeights(address(index));
        vm.warp(eta);
        vm.expectEmit(address(index));
        emit IWeightedHub.WeightsChanged(next);
        vm.prank(stranger);
        factory.executeWeights(address(index));
        assertEq(index.componentWeights(), next);
        assertEq(factory.weightsEta(address(index)), 0);
        (pending,) = factory.pendingWeights(address(index));
        assertEq(pending.length, 0);
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.NoPendingWeights.selector, address(index)));
        factory.executeWeights(address(index));

        // The units follow at the next rebalance: a fill onto the new weights at the quote's prices passes both
        // checks.
        uint256[] memory market = _market(ETH_PRICE, BTC_PRICE, USD_PRICE);
        vm.warp(index.earliestRebalance());
        vm.prank(owner);
        index.startRebalance(0, market, 0.01e18);
        (uint256 auction,) = index.pendingRebalance();
        vm.warp(auction + index.AUCTION_DURATION());
        uint256[] memory fair = _onWeights(index, market);
        uint256[] memory before = index.recordedUnits();
        assertLt(fair[0], before[0], "ETH goes down to 45%");
        assertGt(fair[2], before[2], "dollars go up to 25%");
        executor.execute(index, fair, "");
        assertEq(index.recordedUnits(), fair);
    }

    /// @dev Only the index's creator proposes; the weights obey creation's rule, each at least a basis point and all
    ///      summing to TOTAL_WEIGHT, one for each component; and only an index of this factory takes a proposal.
    function test_onlyTheCreatorProposesValidWeights() public {
        uint256[] memory next = _weights(4500, 3000, 2500);
        address[2] memory others = [owner, stranger];
        for (uint256 i = 0; i < others.length; ++i) {
            vm.prank(others[i]);
            vm.expectRevert(abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, others[i]));
            factory.proposeWeights(address(index), next);
        }
        vm.prank(creator);
        vm.expectRevert(abi.encodeWithSelector(IXindexErrors.NotIndex.selector, stranger));
        factory.proposeWeights(stranger, next);

        uint256[][4] memory bad =
            [_weights(5000, 5000, 0), _weights(10_001, 0, 0), _weights(4500, 3000, 2499), new uint256[](2)];
        bad[3][0] = 5000;
        bad[3][1] = 5000;
        for (uint256 i = 0; i < bad.length; ++i) {
            vm.prank(creator);
            vm.expectRevert(IWeightedIndexFactory.InvalidWeights.selector);
            factory.proposeWeights(address(index), bad[i]);
        }
        // A basis point is enough: a coin is phased out, never dropped.
        vm.prank(creator);
        factory.proposeWeights(address(index), _weights(9998, 1, 1));
    }

    /// @dev A second proposal replaces the first and restarts the notice; the creator, the owner and the guardian
    ///      cancel one, nobody else; and one left beyond its window can no longer apply.
    function test_aProposalIsReplacedCancelledOrExpires() public {
        vm.prank(creator);
        factory.proposeWeights(address(index), _weights(4500, 3000, 2500));
        vm.warp(block.timestamp + 3 days);
        vm.prank(creator);
        factory.proposeWeights(address(index), _weights(4000, 3000, 3000));
        assertEq(factory.weightsEta(address(index)), block.timestamp + 7 days, "the notice restarts");

        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, stranger));
        factory.cancelWeights(address(index));
        address[3] memory cancellers = [creator, owner, guardian];
        for (uint256 i = 0; i < cancellers.length; ++i) {
            vm.prank(creator);
            factory.proposeWeights(address(index), _weights(4500, 3000, 2500));
            vm.expectEmit(address(factory));
            emit IWeightedIndexFactory.WeightsCancelled(address(index));
            vm.prank(cancellers[i]);
            factory.cancelWeights(address(index));
            assertEq(factory.weightsEta(address(index)), 0);
        }
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.NoPendingWeights.selector, address(index)));
        factory.cancelWeights(address(index));

        vm.prank(creator);
        factory.proposeWeights(address(index), _weights(4500, 3000, 2500));
        uint256 deadline = factory.weightsEta(address(index)) + factory.PROPOSAL_WINDOW();
        vm.warp(deadline + 1);
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.WeightsExpired.selector, address(index), deadline));
        factory.executeWeights(address(index));
    }

    /// @dev No change applies while a rebalance is live, so a fill is always judged on the weights its auction
    ///      started with; once the auction is over, it applies.
    function test_noChangeAppliesDuringARebalance() public {
        vm.prank(creator);
        factory.proposeWeights(address(index), _weights(4500, 3000, 2500));
        uint256 applies = factory.weightsEta(address(index));
        vm.warp(applies);
        vm.warp(index.earliestRebalance() > block.timestamp ? index.earliestRebalance() : block.timestamp);
        _startRebalance(index, 0);
        (uint256 eta,) = index.pendingRebalance();
        vm.expectRevert(abi.encodeWithSelector(IWeightedHub.RebalancePending.selector, eta + index.AUCTION_DURATION()));
        factory.executeWeights(address(index));
        vm.warp(eta + index.AUCTION_DURATION() + 1);
        factory.executeWeights(address(index));
        assertEq(index.componentWeights(), _weights(4500, 3000, 2500));
    }

    /// @dev Only the factory writes an index's weights, and only one for each component.
    function test_onlyTheFactoryWritesTheWeights() public {
        vm.expectRevert(IWeightedHub.NotFactory.selector);
        index.setWeights(_weights(4500, 3000, 2500));
        vm.prank(address(factory));
        vm.expectRevert(IWeightedHub.InvalidComponents.selector);
        index.setWeights(new uint256[](2));
    }

    /// @dev Creating an index and issuing its first shares in one call costs about what the two cost apart, some
    ///      110,000 gas a component. So it fits five sixths of EIP-7825's 2^24 cap up to a hundred and twenty-five
    ///      components (13.4M), with every touched account cold. At MAX_COMPONENTS it passes
    ///      the cap itself, and such an index is created with `createIndex` and issued afterwards, each of which fits
    ///      on its own (`test_theMostComponentsFitOneTransaction`). Real tokens transfer dearer than these mocks.
    function test_aCreationWithItsFirstIssueFitsOneTransaction() public {
        uint256 used = _createAndIssueWide(WIDEST_FIRST_ISSUE);
        emit log_named_uint("createAndIssue of 125", used);
        // As above, the bound is the release build's: `forge coverage`'s unoptimized build costs more.
        if (!vm.isContext(VmSafe.ForgeContext.Coverage)) assertLt(used, uint256(1 << 24) * 5 / 6);

        used = _createAndIssueWide(factory.MAX_COMPONENTS());
        emit log_named_uint("createAndIssue of 200", used);
        assertGt(used, uint256(1 << 24), "the widest index is created and issued in two transactions");
    }

    /// @dev Lists `n` new tokens, where `n` divides TOTAL_WEIGHT, and has `creator`
    ///      create an index of them all, equally weighted, with a first issue of two shares, every touched account
    ///      cold. Returns the creation's gas.
    function _createAndIssueWide(uint256 n) internal returns (uint256 used) {
        IWeightedIndexFactory.ComponentSpec[] memory specs = new IWeightedIndexFactory.ComponentSpec[](n);
        vm.startPrank(owner);
        for (uint256 i = 0; i < n; ++i) {
            MockERC20 token = new MockERC20("T", "T", 18);
            factory.proposeListing(address(token));
            specs[i] = _spec(address(token), 10_000 / n, 1e18);
        }
        vm.stopPrank();
        vm.warp(block.timestamp + factory.LISTING_DELAY());
        IWeightedIndexFactory.IndexParams memory params = _params();
        string memory name = string.concat("Wide", vm.toString(n));
        address predicted = factory.predictIndexAddress(creator, name, "WIDE", specs, params);
        uint256 shares = 2e18;
        vm.startPrank(creator);
        for (uint256 i = 0; i < n; ++i) {
            factory.executeListing(specs[i].token);
            uint256 amount = Math.mulDiv(shares, specs[i].units, 1e18, Math.Rounding.Ceil);
            MockERC20(specs[i].token).mint(creator, amount);
            MockERC20(specs[i].token).approve(predicted, amount);
        }
        vm.stopPrank();
        for (uint256 i = 0; i < n; ++i) {
            vm.cool(specs[i].token);
        }
        vm.cool(address(factory));
        vm.cool(factory.IMPLEMENTATION());
        vm.prank(creator);
        uint256 before = gasleft();
        WeightedHub wide = WeightedHub(factory.createAndIssue(name, "WIDE", specs, params, shares, alice));
        used = before - gasleft();
        assertEq(address(wide), predicted);
        assertEq(wide.balanceOf(alice), shares);
        assertEq(wide.componentCount(), n);
    }

    /// @dev A factory needs a math with code: the implementation it deploys calls it on every fill.
    function test_aFactoryNeedsAMathWithCode() public {
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.NotAContract.selector, stranger));
        new WeightedIndexFactory(owner, guardian, stranger);
    }
}
