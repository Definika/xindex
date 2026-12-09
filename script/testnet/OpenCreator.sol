// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {IWeightedIndexFactory} from "../../src/interfaces/IWeightedIndexFactory.sol";

/// @title OpenCreator
/// @notice Testnet only: lets any wallet create an index on a factory that admits only the creators its owner
///         approved. The owner approves this contract once; anyone then creates through it, and the factory's creator
///         role is offered to the caller in the same call, which the caller takes with the factory's
///         `acceptCreator(index)`. Until then this contract is the index's creator, and the creator's fees accrue to
///         it, where nothing can move them.
/// @dev A mainnet keeps the gate: a creator can make an index off its weights and drain whoever mints it
///      (CLAUDE.md, "An index created off its weights"), which on a testnet's faucet tokens takes nothing of value.
///      The constructor refuses every chain but Sepolia, Base Sepolia and a local one, and the factory still admits
///      it only on its owner's approval. It holds nothing and has no owner.
contract OpenCreator {
    /// @notice The factory this contract creates on.
    IWeightedIndexFactory public immutable FACTORY;

    /// @notice This contract was deployed on chain `chainId`, which is not a test network.
    error NotATestnet(uint256 chainId);

    /// @param factory The factory to create on; its owner approves this contract as a creator.
    constructor(IWeightedIndexFactory factory) {
        if (block.chainid != 11_155_111 && block.chainid != 84_532 && block.chainid != 31_337) {
            revert NotATestnet(block.chainid);
        }
        FACTORY = factory;
    }

    /// @notice Creates an index as {IWeightedIndexFactory.createIndex} does, forwarding the creation fee, and offers
    ///         the caller its creator role.
    /// @return index The new index, whose creator role the caller takes with `FACTORY.acceptCreator(index)`.
    function createIndex(
        string calldata name,
        string calldata symbol,
        IWeightedIndexFactory.ComponentSpec[] calldata components,
        IWeightedIndexFactory.IndexParams calldata params
    ) external payable returns (address index) {
        index = FACTORY.createIndex{value: msg.value}(name, symbol, components, params);
        FACTORY.transferCreator(index, msg.sender);
    }
}
