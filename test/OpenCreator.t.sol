// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.24;

import {OpenCreator} from "../script/testnet/OpenCreator.sol";
import {IWeightedIndexFactory} from "../src/interfaces/IWeightedIndexFactory.sol";
import {IXindexErrors} from "../src/interfaces/IXindexErrors.sol";
import {WeightedHub} from "../src/WeightedHub.sol";
import {WeightedTest} from "./WeightedTest.sol";

contract OpenCreatorTest is WeightedTest {
    OpenCreator open;

    function setUp() public {
        _deploy();
        _listAll();
        open = new OpenCreator(factory);
        _approveCreator(address(open));
    }

    function test_anyWalletCreatesAndTakesTheCreatorRole() public {
        assertFalse(factory.isApprovedCreator(stranger));
        vm.prank(stranger);
        address index = open.createIndex("Open", "OPN", _defaultSpecs(), _params());

        assertTrue(factory.isIndex(index));
        assertEq(factory.creatorOf(index), address(open), "the relay is the creator until the caller accepts");
        assertEq(factory.pendingCreatorOf(index), stranger);

        vm.prank(stranger);
        factory.acceptCreator(index);
        assertEq(factory.creatorOf(index), stranger);
        assertEq(factory.pendingCreatorOf(index), address(0));
        assertEq(WeightedHub(index).componentTokens().length, 3);
    }

    function test_theCreationFeeIsForwarded() public {
        address recipient = makeAddr("platform");
        vm.prank(owner);
        factory.setFeePolicy(0, 0, 0, recipient, 0.01 ether);
        vm.deal(stranger, 1 ether);
        vm.prank(stranger);
        open.createIndex{value: 0.01 ether}("Open", "OPN", _defaultSpecs(), _params());
        assertEq(recipient.balance, 0.01 ether);
        assertEq(address(open).balance, 0);
    }

    function test_onlyTheCallerCanTakeTheRole() public {
        vm.prank(stranger);
        address index = open.createIndex("Open", "OPN", _defaultSpecs(), _params());
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(IXindexErrors.Unauthorized.selector, alice));
        factory.acceptCreator(index);
    }

    function test_withoutTheOwnersApprovalItCreatesNothing() public {
        vm.prank(owner);
        factory.setApprovedCreator(address(open), false);
        vm.prank(stranger);
        vm.expectRevert(abi.encodeWithSelector(IWeightedIndexFactory.CreatorNotApproved.selector, address(open)));
        open.createIndex("Open", "OPN", _defaultSpecs(), _params());
    }

    function test_itDeploysOnTheTestNetworksAlone() public {
        for (uint256 id = 0; id < 3; ++id) {
            uint256 chainId = [uint256(1), 56, 8453][id];
            vm.chainId(chainId);
            vm.expectRevert(abi.encodeWithSelector(OpenCreator.NotATestnet.selector, chainId));
            new OpenCreator(factory);
        }
        vm.chainId(11_155_111);
        assertEq(address(new OpenCreator(factory).FACTORY()), address(factory));
        vm.chainId(84_532);
        assertEq(address(new OpenCreator(factory).FACTORY()), address(factory));
    }
}
