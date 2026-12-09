// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {Script, console2} from "forge-std/Script.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IWeightedIndexFactory} from "../src/interfaces/IWeightedIndexFactory.sol";
import {MainnetAddresses} from "./MainnetAddresses.sol";
import {BnbChainAddresses} from "./BnbChainAddresses.sol";
import {BaseAddresses} from "./BaseAddresses.sol";
import {Listings} from "./Listings.sol";
import {ScriptLists} from "./ScriptLists.sol";
import {ScriptUtils} from "./ScriptUtils.sol";

/// @notice Drives the listings of `WeightedIndexFactory`, where the owner's `listToken` lists a token at once. The
///         script never lists a token on its own: a token never listed is listed only when named in V5_LIST, and a
///         delisted one only when named in V5_RELIST, so a token the guardian delisted is not listed again by a
///         routine run (RT-06).
///
///   Listings, for an owner that is a key you hold (testnets and local forks; a contract owner cannot sign, and this
///   reverts with OwnerIsContract: use `safe`):
///     V5_MODE=list V5_FACTORY=0x... V5_WHITELIST=<tokens> V5_LIST=<tokens> V5_USDC=0x... V5_USDT=0x... \
///       forge script script/ConfigureWeighted.s.sol --rpc-url <rpc> --account <owner key> --sender <owner> --broadcast
///   Listings for a Safe owner: log each `listToken` calldata to sign in the Safe app, each to the factory with no
///   value, under a line naming the token, its tier and its address. Nothing is broadcast:
///     V5_MODE=safe V5_FACTORY=0x... V5_WHITELIST=default V5_LIST=all forge script script/ConfigureWeighted.s.sol \
///       --rpc-url mainnet
///
/// Env:
///   V5_MODE       `list`, `safe`, or `status` (read-only: what is listed, per token).
///   V5_FACTORY    Deployed WeightedIndexFactory.
///   V5_WHITELIST  `default` for the first four of `Listings`, `wide` for the rest (both chain 1 only), `bnb` for the
///                 BNB Chain list of `BnbChainAddresses` (chain 56 only), `base` for the Base list of `BaseAddresses`
///                 (chain 8453 only), or comma-separated token addresses.
///   V5_LIST       Optional. Tokens never listed that list and safe mode may list: comma-separated addresses, or `all`
///                 for every token of the list. Leave it unset on a routine run.
///   V5_RELIST     Optional. Comma-separated delisted tokens that list and safe mode may list again.
///   V5_USDC, V5_USDT  The deployment's mint currencies, the USDC and USDT DeployWeighted was given, which list and
///                 safe mode never list as components (A7-22). Required off Ethereum and BNB Chain; on those two
///                 they default to the chain's address book, and nothing else is accepted there.
contract ConfigureWeighted is Script {
    /// @notice What `status` found for one token.
    /// @param token The token.
    /// @param listed Whether it is whitelisted.
    struct Report {
        address token;
        bool listed;
    }

    /// @notice Fewest and most decimals the whitelist policy accepts for a component.
    uint8 public constant MIN_DECIMALS = 6;
    uint8 public constant MAX_DECIMALS = 18;
    /// @notice How many of `Listings`' coins the `default` list takes, listed first there: WETH, WBTC, LINK and UNI.
    uint256 public constant DEFAULT_COUNT = ScriptLists.DEFAULT_COUNT;

    /// @notice V5_MODE is not one of the modes above.
    error UnknownMode(string mode);
    /// @notice A broadcasting mode needs an owner that can sign, and this factory's owner is a contract (a Safe on
    ///         mainnet). Use `safe` and submit the calldata it logs from the owner.
    error OwnerIsContract(address owner);
    /// @notice Off Ethereum, BNB Chain and Base the mint currency `name` must be given: only the deployment knows it.
    error MintCurrencyRequired(string name);
    /// @notice On Ethereum, BNB Chain and Base the mint currencies are the chain's address book's; `name` named
    ///         another.
    error MintCurrencyOverride(string name, address given);

    /// @notice Reads the V5_ variables and runs the mode.
    function run() external {
        IWeightedIndexFactory factory = IWeightedIndexFactory(vm.envAddress("V5_FACTORY"));
        address[] memory list = resolveList(vm.envString("V5_WHITELIST"));
        address[] memory firstListings = resolveFirstListings(vm.envOr("V5_LIST", string("")), list);
        address[] memory relist = parseAddresses(vm.envOr("V5_RELIST", string("")));
        string memory mode = vm.envString("V5_MODE");
        bool lists = ScriptUtils.same(mode, "list");
        if (lists || ScriptUtils.same(mode, "safe")) {
            // Both modes list, so both refuse the same mint currencies as components (A7-22).
            address[2] memory currencies = _mintCurrencies();
            if (lists) {
                listTokens(factory, list, firstListings, relist, currencies);
                return;
            }
            (bytes[] memory calls, string[] memory labels) =
                safeCalldata(factory, list, firstListings, relist, currencies);
            console2.log("Safe transactions to the factory, value 0:", address(factory));
            _logCalls(calls, labels);
        } else if (ScriptUtils.same(mode, "status")) {
            status(factory, list);
        } else {
            revert UnknownMode(mode);
        }
    }

    // ---------------------------------------------------------------------
    // Lists
    // ---------------------------------------------------------------------

    /// @notice The first four of `Listings`: WETH, WBTC, LINK and UNI.
    function defaultMainnetList() public pure returns (address[] memory list) {
        return ScriptLists.defaultMainnet();
    }

    /// @notice The rest of `Listings`: the wide list.
    function wideMainnetList() public pure returns (address[] memory list) {
        return ScriptLists.wideMainnet();
    }

    /// @notice The BNB Chain list, every coin of `BnbChainAddresses`.
    function bnbList() public pure returns (address[] memory list) {
        return BnbChainAddresses.all();
    }

    /// @notice The Base list, every coin of `BaseAddresses`.
    function baseList() public pure returns (address[] memory list) {
        return BaseAddresses.all();
    }

    /// @notice `default` and `wide` on chain 1 only, `bnb` on chain 56 only, `base` on chain 8453 only; anything else
    ///         is parsed as comma-separated token addresses. Reverts on a token named twice (RT-24). The lists are
    ///         `ScriptLists`', which the admission check resolves the same way.
    function resolveList(string memory raw) public view returns (address[] memory list) {
        return ScriptLists.resolve(raw);
    }

    /// @notice Comma-separated addresses; an empty string is an empty list.
    function parseAddresses(string memory raw) public pure returns (address[] memory addresses) {
        return ScriptLists.parse(raw);
    }

    /// @notice V5_LIST: `all` names every token of the list; anything else is parsed as addresses (RT-06).
    function resolveFirstListings(string memory raw, address[] memory list) public pure returns (address[] memory) {
        return ScriptUtils.same(raw, "all") ? list : parseAddresses(raw);
    }

    // ---------------------------------------------------------------------
    // Listings
    // ---------------------------------------------------------------------

    /// @notice Owner only. Lists every token of the list that is never listed and named in `firstListings`, or
    ///         delisted and named in `relist`; anything else is skipped with its reason logged. Reverts OwnerIsContract
    ///         when the owner cannot sign.
    function listTokens(
        IWeightedIndexFactory factory,
        address[] memory list,
        address[] memory firstListings,
        address[] memory relist,
        address[2] memory currencies
    ) public {
        ScriptLists.requireUnique(list);
        _requireSigningOwner(factory);
        vm.startBroadcast();
        for (uint256 i = 0; i < list.length; ++i) {
            if (!_shouldList(factory, list[i], firstListings, relist, currencies)) continue;
            factory.listToken(list[i]);
            console2.log("listed", list[i]);
        }
        vm.stopBroadcast();
    }

    /// @notice Any account, nothing broadcast. For a Safe owner: the `listToken` calldata of every token `listTokens`
    ///         would submit, and a label for each naming the token's symbol, its tier and its address (RT-06).
    function safeCalldata(
        IWeightedIndexFactory factory,
        address[] memory list,
        address[] memory firstListings,
        address[] memory relist,
        address[2] memory currencies
    ) public view returns (bytes[] memory calls, string[] memory labels) {
        ScriptLists.requireUnique(list);
        bool[] memory chosen = new bool[](list.length);
        uint256 count = 0;
        for (uint256 i = 0; i < list.length; ++i) {
            chosen[i] = _shouldList(factory, list[i], firstListings, relist, currencies);
            if (chosen[i]) ++count;
        }
        calls = new bytes[](count);
        labels = new string[](count);
        count = 0;
        for (uint256 i = 0; i < list.length; ++i) {
            if (!chosen[i]) continue;
            calls[count] = abi.encodeCall(IWeightedIndexFactory.listToken, (list[i]));
            labels[count] = string.concat(
                "listToken ", ScriptUtils.symbolOf(list[i]), tierLabel(list[i]), " ", vm.toString(list[i])
            );
            ++count;
        }
    }

    function _logCalls(bytes[] memory calls, string[] memory labels) private pure {
        for (uint256 i = 0; i < calls.length; ++i) {
            console2.log(labels[i]);
            console2.logBytes(calls[i]);
        }
    }

    /// @notice ` (<tier>)` for a token a chain's list records a tier for, and nothing for any other.
    function tierLabel(address token) public pure returns (string memory) {
        Listings.Tier tier = Listings.tierOf(token);
        if (tier == Listings.Tier.Unrecorded) tier = BnbChainAddresses.tierOf(token);
        if (tier == Listings.Tier.Unrecorded) tier = BaseAddresses.tierOf(token);
        return tier == Listings.Tier.Unrecorded ? "" : string.concat(" (", Listings.tierName(tier), ")");
    }

    /// @dev Whether `token` is listed: not listed yet, named in V5_LIST if never listed or in V5_RELIST if delisted, and
    ///      inside the policy. The reason is logged for everything skipped.
    function _shouldList(
        IWeightedIndexFactory factory,
        address token,
        address[] memory firstListings,
        address[] memory relist,
        address[2] memory currencies
    ) private view returns (bool) {
        if (factory.isWhitelisted(token)) return false;
        // A listing records the token's decimals and a delisting keeps them, and the policy below lists no token of
        // fewer than six. So recorded decimals tell a delisted token from one never listed.
        bool everListed = factory.decimalsOf(token) != 0;
        if (!everListed && !_contains(firstListings, token)) {
            console2.log("skipped, never listed; name it in V5_LIST to list it", token);
            return false;
        }
        if (everListed && !_contains(relist, token)) {
            console2.log("skipped, delisted; name it in V5_RELIST to list it again", token);
            return false;
        }
        return _followsPolicy(token, currencies);
    }

    /// @dev The parts of the whitelist policy a script can check: a token with code and 6 to 18 decimals, and no mint
    ///      currency as a component, neither the deployment's (`currencies`) nor Ethereum's, BNB Chain's or Base's.
    function _followsPolicy(address token, address[2] memory currencies) private view returns (bool) {
        if (
            token == currencies[0] || token == currencies[1] || token == MainnetAddresses.USDC
                || token == MainnetAddresses.USDT || token == BnbChainAddresses.USDC || token == BnbChainAddresses.USDT
                || token == BaseAddresses.USDC || token == BaseAddresses.USDT
        ) {
            console2.log("skipped, a mint currency is not a component", token);
            return false;
        }
        if (token.code.length == 0) {
            console2.log("skipped, the token has no code", token);
            return false;
        }
        (bool answered, uint8 decimals) = ScriptUtils.decimalsOf(token);
        // One of Coinbase's stock tokens answers no call in an EVM without Base's precompiles, this script's own
        // under Foundry before v1.8.4: its decimals are then the address book's, which the fork suite reads from
        // Base's node. The factory reads them from the token itself when the listing lands.
        if (!answered && block.chainid == BaseAddresses.CHAIN_ID && BaseAddresses.isStock(token)) {
            answered = true;
            decimals = BaseAddresses.STOCK_DECIMALS;
        }
        if (!answered || decimals < MIN_DECIMALS || decimals > MAX_DECIMALS) {
            console2.log("skipped, the whitelist policy needs 6 to 18 decimals", token);
            return false;
        }
        return true;
    }

    /// @notice The deployment's two mint currencies, which no whitelist entry may name as a component (A7-22): on
    ///         Ethereum and BNB Chain the chain's address book's USDC and USDT, which may be named but not replaced;
    ///         elsewhere `usdc` and `usdt`, the V5_USDC and V5_USDT that DeployWeighted was given as USDC and USDT,
    ///         both required.
    function mintCurrencies(address usdc, address usdt) public view returns (address[2] memory currencies) {
        bool bnb = block.chainid == BnbChainAddresses.CHAIN_ID;
        bool base = block.chainid == BaseAddresses.CHAIN_ID;
        address bookUsdc = base ? BaseAddresses.USDC : bnb ? BnbChainAddresses.USDC : MainnetAddresses.USDC;
        address bookUsdt = base ? BaseAddresses.USDT : bnb ? BnbChainAddresses.USDT : MainnetAddresses.USDT;
        currencies[0] = _mintCurrency("V5_USDC", usdc, bookUsdc);
        currencies[1] = _mintCurrency("V5_USDT", usdt, bookUsdt);
    }

    function _mintCurrency(string memory name, address given, address pinned) private view returns (address) {
        if (
            block.chainid == 1 || block.chainid == BnbChainAddresses.CHAIN_ID || block.chainid == BaseAddresses.CHAIN_ID
        ) {
            if (given != address(0) && given != pinned) revert MintCurrencyOverride(name, given);
            return pinned;
        }
        if (given == address(0)) revert MintCurrencyRequired(name);
        return given;
    }

    /// @dev {mintCurrencies} from V5_USDC and V5_USDT.
    function _mintCurrencies() private view returns (address[2] memory) {
        return mintCurrencies(vm.envOr("V5_USDC", address(0)), vm.envOr("V5_USDT", address(0)));
    }

    function _requireSigningOwner(IWeightedIndexFactory factory) private view {
        address factoryOwner = Ownable(address(factory)).owner();
        bytes memory ownerCode = factoryOwner.code;
        if (ownerCode.length != 0 && !ScriptUtils.isDelegatedAccount(ownerCode)) revert OwnerIsContract(factoryOwner);
    }

    // ---------------------------------------------------------------------
    // Status
    // ---------------------------------------------------------------------

    /// @notice Any account, read-only. For every token of the list: listed or not.
    function status(IWeightedIndexFactory factory, address[] memory list)
        public
        view
        returns (Report[] memory reports)
    {
        reports = new Report[](list.length);
        for (uint256 i = 0; i < list.length; ++i) {
            address token = list[i];
            Report memory report = reports[i];
            report.token = token;
            report.listed = factory.isWhitelisted(token);
            console2.log(token, report.listed ? "listed" : "not listed");
        }
    }

    function _contains(address[] memory list, address token) private pure returns (bool) {
        for (uint256 i = 0; i < list.length; ++i) {
            if (list[i] == token) return true;
        }
        return false;
    }
}
