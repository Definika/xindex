// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {WeightedIndexFactory} from "../src/WeightedIndexFactory.sol";
import {WeightedHub} from "../src/WeightedHub.sol";
import {PythPrices} from "../src/PythPrices.sol";
import {IWeightedIndexFactory} from "../src/interfaces/IWeightedIndexFactory.sol";
import {IPythPrices} from "../src/interfaces/IPythPrices.sol";
import {IXindexErrors} from "../src/interfaces/IXindexErrors.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {MockPyth} from "./mocks/MockPyth.sol";

/// @notice The factory's price feeds and the reader it deploys. A feed is the owner's to propose, behind the listing
///         delay, the guardian's to cancel and anyone's to execute within the window; a factory without an oracle has
///         no feeds to set.
contract PythPricesTest is Test {
    address owner = makeAddr("owner");
    address guardian = makeAddr("guardian");
    address stranger = makeAddr("stranger");
    bytes32 constant FEED = keccak256("ETH/USD");

    MockPyth pyth;
    WeightedIndexFactory factory;
    MockERC20 token;

    function setUp() public {
        vm.warp(1_800_000_000);
        pyth = new MockPyth();
        pyth.addFeed(FEED);
        factory = new WeightedIndexFactory(owner, guardian, address(pyth));
        token = new MockERC20("Ether", "ETH", 18);
    }

    function _feed(bytes32 id, IPythPrices.FeedKind kind) internal pure returns (IPythPrices.PriceFeed memory) {
        return IPythPrices.PriceFeed({id: id, kind: kind});
    }

    /// @dev The factory deploys the reader with the chain's Pyth and itself, and the implementation every index clones
    ///      reads it; a factory built without Pyth has neither, and its implementation reads nothing.
    function test_theFactoryDeploysItsReader() public {
        PythPrices prices = PythPrices(factory.PRICES());
        assertEq(prices.PYTH(), address(pyth));
        assertEq(prices.FACTORY(), address(factory));
        assertEq(WeightedHub(factory.IMPLEMENTATION()).PRICES(), address(prices));

        WeightedIndexFactory bare = new WeightedIndexFactory(owner, guardian, address(0));
        assertEq(bare.PRICES(), address(0));
        assertEq(WeightedHub(bare.IMPLEMENTATION()).PRICES(), address(0));
        vm.prank(owner);
        vm.expectRevert(IWeightedIndexFactory.NoOracle.selector);
        bare.proposePriceFeed(address(token), _feed(FEED, IPythPrices.FeedKind.Token));

        vm.expectRevert(IXindexErrors.ZeroAddress.selector);
        new PythPrices(address(0));
    }

    /// @dev A feed goes through the listing delay: proposed by the owner alone, executable by anyone from its eta and
    ///      within the window, recorded with its kind, and announced at each step.
    function test_aFeedIsSetBehindTheListingDelay() public {
        IPythPrices.PriceFeed memory feed = _feed(FEED, IPythPrices.FeedKind.Vault);
        vm.prank(stranger);
        vm.expectRevert();
        factory.proposePriceFeed(address(token), feed);

        uint256 eta = block.timestamp + factory.LISTING_DELAY();
        vm.expectEmit(address(factory));
        emit IWeightedIndexFactory.PriceFeedProposed(address(token), FEED, IPythPrices.FeedKind.Vault, eta);
        vm.prank(owner);
        factory.proposePriceFeed(address(token), feed);
        (IPythPrices.PriceFeed memory pending, uint256 pendingEta) = factory.pendingPriceFeed(address(token));
        assertEq(pending.id, FEED);
        assertEq(uint8(pending.kind), uint8(IPythPrices.FeedKind.Vault));
        assertEq(pendingEta, eta);
        assertEq(uint8(factory.priceFeedOf(address(token)).kind), uint8(IPythPrices.FeedKind.None), "not yet");

        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.PriceFeedNotReady.selector, address(token), eta));
        factory.executePriceFeed(address(token));
        vm.prank(owner);
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.PriceFeedPending.selector, address(token), eta));
        factory.proposePriceFeed(address(token), feed);

        vm.warp(eta);
        vm.expectEmit(address(factory));
        emit IWeightedIndexFactory.PriceFeedSet(address(token), FEED, IPythPrices.FeedKind.Vault);
        vm.prank(stranger);
        factory.executePriceFeed(address(token));
        IPythPrices.PriceFeed memory set = factory.priceFeedOf(address(token));
        assertEq(set.id, FEED);
        assertEq(uint8(set.kind), uint8(IPythPrices.FeedKind.Vault));
        (, pendingEta) = factory.pendingPriceFeed(address(token));
        assertEq(pendingEta, 0, "the proposal is spent");
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.NoPendingPriceFeed.selector, address(token)));
        factory.executePriceFeed(address(token));
    }

    /// @dev A proposal left past its window expires: it executes no more, and a new one may replace it.
    function test_anUnexecutedFeedExpires() public {
        vm.prank(owner);
        factory.proposePriceFeed(address(token), _feed(FEED, IPythPrices.FeedKind.Token));
        uint256 deadline = block.timestamp + factory.LISTING_DELAY() + factory.PROPOSAL_WINDOW();
        vm.warp(deadline + 1);
        vm.expectRevert(
            abi.encodeWithSelector(IWeightedIndexFactory.PriceFeedExpired.selector, address(token), deadline)
        );
        factory.executePriceFeed(address(token));
        vm.prank(owner);
        factory.proposePriceFeed(address(token), _feed(FEED, IPythPrices.FeedKind.Multiplier));
    }

    /// @dev The owner or the guardian cancels a pending feed, nobody else, and only one that is pending.
    function test_theOwnerOrGuardianCancelsAFeed() public {
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.NoPendingPriceFeed.selector, address(token)));
        vm.prank(guardian);
        factory.cancelPriceFeed(address(token));

        vm.prank(owner);
        factory.proposePriceFeed(address(token), _feed(FEED, IPythPrices.FeedKind.Token));
        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, stranger));
        factory.cancelPriceFeed(address(token));
        vm.expectEmit(address(factory));
        emit IWeightedIndexFactory.PriceFeedCancelled(address(token));
        vm.prank(guardian);
        factory.cancelPriceFeed(address(token));
        (, uint256 eta) = factory.pendingPriceFeed(address(token));
        assertEq(eta, 0);
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.NoPendingPriceFeed.selector, address(token)));
        factory.executePriceFeed(address(token));
    }

    /// @dev A feed names an id Pyth has on this chain, and kind `None`, which removes a feed, names none.
    function test_aFeedNamesAnIdPythHas() public {
        bytes32 unknown = keccak256("not a feed");
        vm.startPrank(owner);
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.InvalidPriceFeed.selector, unknown));
        factory.proposePriceFeed(address(token), _feed(unknown, IPythPrices.FeedKind.Token));
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.InvalidPriceFeed.selector, FEED));
        factory.proposePriceFeed(address(token), _feed(FEED, IPythPrices.FeedKind.None));
        factory.proposePriceFeed(address(token), _feed(bytes32(0), IPythPrices.FeedKind.None));
        vm.stopPrank();
    }
}
