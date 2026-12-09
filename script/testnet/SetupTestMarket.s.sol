// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {Script, console2} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {SafeCast} from "@openzeppelin/contracts/utils/math/SafeCast.sol";
import {IUniswapV3FactoryRead} from "../interfaces/IUniswapV3FactoryRead.sol";
import {IUniswapV3PoolRead} from "../interfaces/IUniswapV3PoolRead.sol";
import {INonfungiblePositionManager} from "../interfaces/INonfungiblePositionManager.sol";
import {IUniswapV3FactorySetup} from "../interfaces/IUniswapV3FactorySetup.sol";
import {IUniswapV3PoolSetup} from "../interfaces/IUniswapV3PoolSetup.sol";
import {ScriptUtils} from "../ScriptUtils.sol";
import {IWETH9} from "../interfaces/IWETH9.sol";
import {FaucetToken} from "./FaucetToken.sol";

/// @notice Builds a test market for Xindex on Sepolia or Base Sepolia, with Uniswap V3 pools at mainnet-like prices for
///         the zap to swap through. Nothing in Xindex reads a price: the pools exist only so V3 routes work.
///         - Sepolia: faucet stand-ins for USDC, WBTC, LINK and UNI, each with a WETH pool.
///         - Base Sepolia: faucet stand-ins for USDC and USDT, WBTC and four stocks (NVDA, AAPL, TSLA, COIN). tUSDC has
///           a WETH pool; every other token pairs with tUSDC, which the deployer holds in any amount, so those pools
///           are deep without ether, which is scarce there. The stocks' prices are round placeholders.
///         Two runs, from the same account, in separate blocks:
///
///   1. MARKET_MODE=create forge script script/testnet/SetupTestMarket.s.sol --rpc-url <chain> \
///        --account <deployer> --broadcast
///      Deploys the tokens, then creates and prices the pools the zap swaps through.
///   2. MARKET_MODE=seed MARKET_TOKENS=<addresses logged by create> forge script ... --broadcast
///      Adds liquidity: the WETH pools from the deployer's ether, the tUSDC pools from its tUSDC.
///
/// Deploy the Xindex factory and propose the listings once `seed` has run. The pools only need liquidity before anyone
/// mints or burns through them.
///
/// Env:
///   MARKET_MODE      `create` or `seed`.
///   MARKET_TOKENS    `seed` only: the comma-separated token addresses `create` logged, in the same order.
///   USD_POOL_WETH    `seed` only: WETH for the tUSDC pool, in wei. Default DEFAULT_USD_POOL_WETH.
///   TOKEN_POOL_WETH  `seed` only: WETH for each other pool, in wei. Default DEFAULT_TOKEN_POOL_WETH.
contract SetupTestMarket is Script {
    using SafeERC20 for IERC20;

    /// @notice A test token and its WETH pool.
    /// @param name ERC-20 name.
    /// @param symbol ERC-20 symbol; `seed` identifies the tokens by it.
    /// @param decimals Token decimals.
    /// @param fee Fee tier of the token's pool: POOL_FEE_LOW or POOL_FEE_MEDIUM.
    /// @param pairPerToken Raw units of the pool's other token per whole token at the starting price, which sizes the
    ///        pool: WETH wei for a WETH pool, tUSDC's raw units for a tUSDC pool.
    /// @param supply Minted to the deployer at creation, for pool liquidity.
    /// @param dripAmount What each faucet drip mints.
    /// @param currency A mint and burn currency, never listed as a component.
    /// @param pairsWithUsd Its pool pairs it with the market's first token, tUSDC, instead of WETH.
    struct Spec {
        string name;
        string symbol;
        uint8 decimals;
        uint24 fee;
        uint256 pairPerToken;
        uint256 supply;
        uint256 dripAmount;
        bool currency;
        bool pairsWithUsd;
    }

    /// @notice Uniswap V3 contracts and WETH the market is built on.
    /// @param factory Uniswap V3 factory that creates the pools.
    /// @param positionManager NonfungiblePositionManager that adds liquidity.
    /// @param weth Wrapped ether every pool pairs with.
    struct Uniswap {
        address factory;
        address positionManager;
        address weth;
    }

    /// @notice Fee tiers the market's pools use (0.05% and 0.3%) and their Uniswap V3 tick spacings.
    uint24 public constant POOL_FEE_LOW = ScriptUtils.POOL_FEE_LOW;
    uint24 public constant POOL_FEE_MEDIUM = ScriptUtils.POOL_FEE_MEDIUM;
    int24 public constant TICK_SPACING_LOW = 10;
    int24 public constant TICK_SPACING_MEDIUM = 60;
    /// @notice Decimals of the test tokens that mirror 18-decimal mainnet tokens.
    uint8 public constant STANDARD_DECIMALS = 18;
    /// @notice Decimals of the dollar stand-ins, as USDC's and USDT's, and of tWBTC and the stocks, as WBTC's and
    ///         Coinbase's stock tokens'.
    uint8 public constant USD_DECIMALS = 6;
    uint8 public constant EIGHT_DECIMALS = 8;
    /// @notice What a faucet drip mints: 100 of a dollar stand-in, a thousandth of tWBTC, one stock.
    uint256 public constant USD_DRIP = 100e6;
    uint256 public constant BTC_DRIP = 0.001e8;
    uint256 public constant STOCK_DRIP = 1e8;
    /// @notice Supplies minted to the deployer: one million tUSDT (and Sepolia's tUSDC), 100,000 of each stock.
    uint256 public constant MILLION_USD = 1_000_000e6;
    uint256 public constant STOCK_SUPPLY = 100_000e8;

    /// @notice The two chains {run} accepts.
    uint256 public constant SEPOLIA_CHAIN_ID = 11_155_111;
    uint256 public constant BASE_SEPOLIA_CHAIN_ID = 84_532;
    /// @dev Checked on Sepolia: the position manager's `factory()` and `WETH9()` return these, and so
    ///      does QuoterV2 0xEd1f6473345F45b75F8179591dd5bA1888cf2FB3.
    address public constant SEPOLIA_UNISWAP_V3_FACTORY = 0x0227628f3F023bb0B980b67D528571c95c6DaC1c;
    address public constant SEPOLIA_POSITION_MANAGER = 0x1238536071E1c677A632429e3655c799b22cDA52;
    address public constant SEPOLIA_WETH = 0xfFf9976782d46CC05630D1f6eBAb18b2324d6B14;
    /// @notice Sepolia's Universal Router, which `Deploy` takes as UNIVERSAL_ROUTER there. The script only logs it:
    ///         the market itself is V3 pools, which the router reaches. There are no V4 pools on this market.
    address public constant SEPOLIA_UNIVERSAL_ROUTER = 0x3A9D48AB9751398BbFa63ad67599Bb04e4BdF98b;
    /// @dev Checked on Base Sepolia: the position manager's `factory()` and `WETH9()` return these, and the router's
    ///      `poolManager()` is Uniswap's V4 PoolManager there, 0x05E73354cFDd6745C338b50BcFDfA3Aa6fA03408.
    address public constant BASE_SEPOLIA_UNISWAP_V3_FACTORY = 0x4752ba5DBc23f44D87826276BF6Fd6b1C372aD24;
    address public constant BASE_SEPOLIA_POSITION_MANAGER = 0x27F971cb582BF9E50F397e4d29a5C7A34f11faA2;
    address public constant BASE_SEPOLIA_WETH = 0x4200000000000000000000000000000000000006;
    address public constant BASE_SEPOLIA_UNIVERSAL_ROUTER = 0x492E6456D9528771018DeB9E87ef7750EF184104;

    /// @notice Liquidity sits between half and double the starting price: 1.0001^6932 is just above 2.
    int24 public constant RANGE_TICKS = 6932;
    /// @notice `seed` refuses a pool whose square-root price is more than 1/this away from its spec price.
    uint160 public constant PRICE_TOLERANCE_DIVISOR = 100;
    /// @notice WETH `seed` puts in the tUSDC pool unless USD_POOL_WETH is set.
    uint256 public constant DEFAULT_USD_POOL_WETH = 0.3 ether;
    /// @notice WETH `seed` puts in each other pool unless TOKEN_POOL_WETH is set.
    uint256 public constant DEFAULT_TOKEN_POOL_WETH = 0.1 ether;
    /// @notice tUSDC, in its raw units, `seed` puts in each tUSDC pool: 100,000 tUSDC.
    uint256 public constant USD_PAIR_AMOUNT = 100_000e6;

    /// @notice {run} on a chain other than Sepolia or Base Sepolia.
    error NotATestnet(uint256 chainId);
    /// @notice MARKET_MODE is not `create` or `seed`.
    error UnknownMode(string mode);
    /// @notice MARKET_TOKENS lists `given` tokens instead of the `expected` number from {specs}.
    error TokenCountMismatch(uint256 expected, uint256 given);
    /// @notice The token at position `i` does not have the symbol {specs} lists there.
    error UnexpectedToken(uint256 i, address token);
    /// @notice No WETH pool exists for `token` at its spec's fee tier; run `create` first.
    error PoolMissing(address token);
    /// @notice {rangeAround} got a fee tier other than POOL_FEE_LOW or POOL_FEE_MEDIUM.
    error UnsupportedFee(uint24 fee);
    /// @notice `pool`'s square-root price moved more than 1% from the spec's before liquidity was added.
    error PoolPriceMoved(address pool, uint160 current, uint160 expected);

    /// @notice The market of the chain the script runs on: Base Sepolia's there, Sepolia's anywhere else.
    function specs() public view returns (Spec[] memory) {
        return block.chainid == BASE_SEPOLIA_CHAIN_ID ? baseSepoliaSpecs() : sepoliaSpecs();
    }

    /// @notice Sepolia's market, tUSDC first. Prices are mainnet Uniswap time-weighted prices when the market was set
    ///         up, rounded, in WETH. The reference supplies are the mainnet default whitelist's.
    function sepoliaSpecs() public pure returns (Spec[] memory list) {
        list = new Spec[](4);
        list[0] = Spec({
            name: "Xindex Test USDC",
            symbol: "tUSDC",
            decimals: USD_DECIMALS,
            fee: POOL_FEE_LOW,
            pairPerToken: 0.0004167e18,
            supply: MILLION_USD,
            dripAmount: USD_DRIP,
            currency: true,
            pairsWithUsd: false
        });
        list[1] = Spec({
            name: "Xindex Test WBTC",
            symbol: "tWBTC",
            decimals: EIGHT_DECIMALS,
            fee: POOL_FEE_LOW,
            pairPerToken: 31.6e18,
            supply: 10e8,
            dripAmount: BTC_DRIP,
            currency: false,
            pairsWithUsd: false
        });
        list[2] = Spec({
            name: "Xindex Test LINK",
            symbol: "tLINK",
            decimals: STANDARD_DECIMALS,
            fee: POOL_FEE_MEDIUM,
            pairPerToken: 0.0045e18,
            supply: 100_000e18,
            dripAmount: 10e18,
            currency: false,
            pairsWithUsd: false
        });
        list[3] = Spec({
            name: "Xindex Test UNI",
            symbol: "tUNI",
            decimals: STANDARD_DECIMALS,
            fee: POOL_FEE_MEDIUM,
            pairPerToken: 0.00264e18,
            supply: 200_000e18,
            dripAmount: 20e18,
            currency: false,
            pairsWithUsd: false
        });
    }

    /// @notice Base Sepolia's market, tUSDC first: tUSDC pairs with WETH, every other token with tUSDC. Prices are
    ///         mainnet's on 2026-12-09 for ether and bitcoin, rounded (ether at $1,534), and round placeholders for the
    ///         four stocks. The stocks have eight decimals, as Coinbase's stock tokens on Base do.
    function baseSepoliaSpecs() public pure returns (Spec[] memory list) {
        list = new Spec[](7);
        list[0] = _spec(
            "Xindex Test USDC", "tUSDC", USD_DECIMALS, POOL_FEE_LOW, 0.00065e18, 10_000_000e6, USD_DRIP, true, false
        );
        list[1] = _spec("Xindex Test USDT", "tUSDT", USD_DECIMALS, POOL_FEE_LOW, 1e6, MILLION_USD, USD_DRIP, true, true);
        list[2] =
            _spec("Xindex Test WBTC", "tWBTC", EIGHT_DECIMALS, POOL_FEE_LOW, 51_000e6, 100e8, BTC_DRIP, false, true);
        list[3] = _spec(
            "Xindex Test NVIDIA", "tNVDA", EIGHT_DECIMALS, POOL_FEE_MEDIUM, 180e6, STOCK_SUPPLY, STOCK_DRIP, false, true
        );
        list[4] = _spec(
            "Xindex Test Apple", "tAAPL", EIGHT_DECIMALS, POOL_FEE_MEDIUM, 250e6, STOCK_SUPPLY, STOCK_DRIP, false, true
        );
        list[5] = _spec(
            "Xindex Test Tesla", "tTSLA", EIGHT_DECIMALS, POOL_FEE_MEDIUM, 400e6, STOCK_SUPPLY, STOCK_DRIP, false, true
        );
        list[6] = _spec(
            "Xindex Test Coinbase",
            "tCOIN",
            EIGHT_DECIMALS,
            POOL_FEE_MEDIUM,
            300e6,
            STOCK_SUPPLY,
            STOCK_DRIP,
            false,
            true
        );
    }

    /// @notice The Sepolia Uniswap V3 deployment and WETH.
    function sepoliaUniswap() public pure returns (Uniswap memory) {
        return
            Uniswap({
                factory: SEPOLIA_UNISWAP_V3_FACTORY, positionManager: SEPOLIA_POSITION_MANAGER, weth: SEPOLIA_WETH
            });
    }

    /// @notice The Base Sepolia Uniswap V3 deployment and WETH.
    function baseSepoliaUniswap() public pure returns (Uniswap memory) {
        return Uniswap({
            factory: BASE_SEPOLIA_UNISWAP_V3_FACTORY,
            positionManager: BASE_SEPOLIA_POSITION_MANAGER,
            weth: BASE_SEPOLIA_WETH
        });
    }

    /// @notice The Uniswap deployment and Universal Router of the chain the script runs on, Sepolia or Base Sepolia.
    function chainMarket() public view returns (Uniswap memory uniswap, address universalRouter) {
        if (block.chainid == SEPOLIA_CHAIN_ID) return (sepoliaUniswap(), SEPOLIA_UNIVERSAL_ROUTER);
        if (block.chainid == BASE_SEPOLIA_CHAIN_ID) return (baseSepoliaUniswap(), BASE_SEPOLIA_UNIVERSAL_ROUTER);
        revert NotATestnet(block.chainid);
    }

    /// @notice Runs MARKET_MODE on Sepolia or Base Sepolia.
    /// @return tokens The market's tokens, tUSDC first.
    function run() external returns (address[] memory tokens) {
        (Uniswap memory uniswap, address universalRouter) = chainMarket();
        string memory mode = vm.envString("MARKET_MODE");
        if (ScriptUtils.same(mode, "create")) {
            tokens = create(uniswap);
            console2.log("Then list them with V5_LIST=all V5_WHITELIST=%s", whitelist(uniswap.weth, tokens));
        } else if (ScriptUtils.same(mode, "seed")) {
            tokens = vm.envAddress("MARKET_TOKENS", ",");
            seed(
                uniswap,
                tokens,
                vm.envOr("USD_POOL_WETH", DEFAULT_USD_POOL_WETH),
                vm.envOr("TOKEN_POOL_WETH", DEFAULT_TOKEN_POOL_WETH)
            );
            console2.log("Deploy Xindex with OWNER, GUARDIAN, USDC, USDT and:");
            console2.log("  UNIVERSAL_ROUTER=%s", universalRouter);
        } else {
            revert UnknownMode(mode);
        }
    }

    /// @notice Deploys every token in {specs} and creates its pool at the spec price.
    /// @param uniswap The Uniswap deployment to build on.
    /// @return tokens The new tokens, in {specs} order.
    function create(Uniswap memory uniswap) public returns (address[] memory tokens) {
        Spec[] memory list = specs();
        tokens = new address[](list.length);
        vm.startBroadcast();
        for (uint256 i = 0; i < list.length; ++i) {
            Spec memory spec = list[i];
            tokens[i] = address(new FaucetToken(spec.name, spec.symbol, spec.decimals, spec.dripAmount, spec.supply));
            address pair = _pair(uniswap, spec, tokens);
            address pool = IUniswapV3FactorySetup(uniswap.factory).createPool(tokens[i], pair, spec.fee);
            IUniswapV3PoolSetup(pool).initialize(sqrtPriceX96(tokens[i], pair, spec.decimals, spec.pairPerToken));
            console2.log(spec.symbol, tokens[i]);
        }
        vm.stopBroadcast();

        string memory joined = vm.toString(tokens[0]);
        for (uint256 i = 1; i < tokens.length; ++i) {
            joined = string.concat(joined, ",", vm.toString(tokens[i]));
        }
        console2.log("Next, in a later block: MARKET_MODE=seed MARKET_TOKENS=%s", joined);
    }

    /// @notice Wraps ether and adds each pool's liquidity between half and double its current price: the first
    ///         currency's WETH pool gets `usdPoolWeth` of WETH, every other WETH pool `tokenPoolWeth`, and every tUSDC
    ///         pool USD_PAIR_AMOUNT of tUSDC, each matched by up to twice that value of the token. The positions go
    ///         to msg.sender.
    /// @param uniswap The Uniswap deployment `create` used.
    /// @param tokens The tokens `create` logged, in {specs} order.
    /// @param usdPoolWeth WETH wei for a currency's WETH pool.
    /// @param tokenPoolWeth WETH wei for each other WETH pool.
    function seed(Uniswap memory uniswap, address[] memory tokens, uint256 usdPoolWeth, uint256 tokenPoolWeth) public {
        Spec[] memory list = specs();
        if (tokens.length != list.length) revert TokenCountMismatch(list.length, tokens.length);
        address[] memory pools = new address[](list.length);
        uint256 wrap = 0;
        for (uint256 i = 0; i < list.length; ++i) {
            if (!ScriptUtils.same(IERC20Metadata(tokens[i]).symbol(), list[i].symbol)) {
                revert UnexpectedToken(i, tokens[i]);
            }
            address pair = _pair(uniswap, list[i], tokens);
            pools[i] = IUniswapV3FactoryRead(uniswap.factory).getPool(tokens[i], pair, list[i].fee);
            if (pools[i] == address(0)) revert PoolMissing(tokens[i]);
            _checkPrice(list[i], tokens[i], pair, pools[i]);
            if (!list[i].pairsWithUsd) wrap += _pairAmount(list[i], usdPoolWeth, tokenPoolWeth);
        }

        vm.startBroadcast();
        // The script wraps its own ether into the WETH the caller names; tests name a mock.
        // forge-lint: disable-next-line(arbitrary-send-eth)
        IWETH9(uniswap.weth).deposit{value: wrap}();
        for (uint256 i = 0; i < list.length; ++i) {
            _addLiquidity(
                uniswap.positionManager,
                list[i],
                tokens[i],
                _pair(uniswap, list[i], tokens),
                pools[i],
                _pairAmount(list[i], usdPoolWeth, tokenPoolWeth)
            );
        }
        vm.stopBroadcast();

        console2.log("Mint and burn with tUSDC at %s; the pools above are the V3 routes.", tokens[0]);
        console2.log("List the components as `create` logged them, V5_WHITELIST=<token,...>");
    }

    /// @notice `ConfigureWeighted` entries for the market's components, every token but the currencies, with WETH after
    ///         the first: tWBTC, WETH, tLINK, tUNI on Sepolia; tWBTC, WETH, tNVDA, tAAPL, tTSLA, tCOIN on Base Sepolia.
    /// @param weth The Uniswap deployment's WETH.
    /// @param tokens The market's tokens, in {specs} order.
    /// @return entries A V5_WHITELIST value for `ConfigureWeighted`.
    function whitelist(address weth, address[] memory tokens) public view returns (string memory entries) {
        Spec[] memory list = specs();
        for (uint256 i = 0; i < list.length; ++i) {
            if (list[i].currency) continue;
            if (bytes(entries).length == 0) {
                entries = string.concat(vm.toString(tokens[i]), ",", vm.toString(weth));
            } else {
                entries = string.concat(entries, ",", vm.toString(tokens[i]));
            }
        }
    }

    /// @notice Square root of the pool price, token1 raw units per token0 raw unit, in Q64.96, for `token` worth
    ///         `pairPerToken` raw units of `pair` per whole token.
    /// @param token The pool's token.
    /// @param pair The pool's other token, which decides the token order.
    /// @param decimals The token's decimals.
    /// @param pairPerToken Raw units of `pair` per whole token.
    function sqrtPriceX96(address token, address pair, uint8 decimals, uint256 pairPerToken)
        public
        pure
        returns (uint160)
    {
        uint256 oneToken = _wholeToken(decimals);
        uint256 priceX192 = token < pair
            ? Math.mulDiv(pairPerToken, 1 << 192, oneToken)
            : Math.mulDiv(oneToken, 1 << 192, pairPerToken);
        return SafeCast.toUint160(Math.sqrt(priceX192));
    }

    /// @notice Ticks from RANGE_TICKS below `tick` to RANGE_TICKS above it, widened to the fee tier's tick spacing.
    /// @param tick The pool's current tick.
    /// @param fee POOL_FEE_LOW or POOL_FEE_MEDIUM.
    /// @return lower The position's lower tick.
    /// @return upper The position's upper tick.
    function rangeAround(int24 tick, uint24 fee) public pure returns (int24 lower, int24 upper) {
        int24 spacing;
        if (fee == POOL_FEE_LOW) {
            spacing = TICK_SPACING_LOW;
        } else if (fee == POOL_FEE_MEDIUM) {
            spacing = TICK_SPACING_MEDIUM;
        } else {
            revert UnsupportedFee(fee);
        }
        lower = _floorTick(tick - RANGE_TICKS, spacing);
        upper = _floorTick(tick + RANGE_TICKS, spacing);
        if (upper != tick + RANGE_TICKS) upper += spacing;
    }

    function _spec(
        string memory name,
        string memory symbol,
        uint8 decimals,
        uint24 fee,
        uint256 pairPerToken,
        uint256 supply,
        uint256 dripAmount,
        bool currency,
        bool pairsWithUsd
    ) private pure returns (Spec memory) {
        return Spec({
            name: name,
            symbol: symbol,
            decimals: decimals,
            fee: fee,
            pairPerToken: pairPerToken,
            supply: supply,
            dripAmount: dripAmount,
            currency: currency,
            pairsWithUsd: pairsWithUsd
        });
    }

    /// @dev The other token of `spec`'s pool: tUSDC, the market's first token, or WETH.
    function _pair(Uniswap memory uniswap, Spec memory spec, address[] memory tokens) private pure returns (address) {
        return spec.pairsWithUsd ? tokens[0] : uniswap.weth;
    }

    /// @dev What `seed` puts of the pair token in `spec`'s pool.
    function _pairAmount(Spec memory spec, uint256 usdPoolWeth, uint256 tokenPoolWeth) private pure returns (uint256) {
        if (spec.pairsWithUsd) return USD_PAIR_AMOUNT;
        return spec.currency ? usdPoolWeth : tokenPoolWeth;
    }

    function _addLiquidity(
        address positionManager,
        Spec memory spec,
        address token,
        address pair,
        address pool,
        uint256 pairAmount
    ) private {
        INonfungiblePositionManager.MintParams memory params = _mintParams(spec, token, pair, pool, pairAmount);
        IERC20(token)
            .forceApprove(positionManager, token == params.token0 ? params.amount0Desired : params.amount1Desired);
        IERC20(pair).forceApprove(positionManager, pairAmount);
        (uint256 tokenId, uint128 liquidity, uint256 amount0, uint256 amount1) =
            INonfungiblePositionManager(positionManager).mint(params);
        console2.log(spec.symbol, "position", tokenId);
        console2.log("  liquidity %s, raw amounts %s and %s", liquidity, amount0, amount1);
    }

    /// @dev Anyone can move the price of a pool with no liquidity for free, so a pool more than 1% (in square-root
    ///      price) away from its spec price is refused before anything is broadcast.
    function _checkPrice(Spec memory spec, address token, address pair, address pool) private view {
        // Only the current price matters here; the pool has no narrower getter for it.
        // forge-lint: disable-next-line(unused-return)
        (uint160 current,,,,,,) = IUniswapV3PoolRead(pool).slot0();
        uint160 expected = sqrtPriceX96(token, pair, spec.decimals, spec.pairPerToken);
        uint160 tolerance = expected / PRICE_TOLERANCE_DIVISOR;
        if (current > expected + tolerance || current < expected - tolerance) {
            revert PoolPriceMoved(pool, current, expected);
        }
    }

    /// @dev A position between half and double the pool's current price, holding `pairAmount` of the pair token and up
    ///      to twice its value in `token` at the spec price, owned by msg.sender.
    function _mintParams(Spec memory spec, address token, address pair, address pool, uint256 pairAmount)
        private
        view
        returns (INonfungiblePositionManager.MintParams memory params)
    {
        // Only the current tick matters here; the pool has no narrower getter for it.
        // forge-lint: disable-next-line(unused-return)
        (, int24 tick,,,,,) = IUniswapV3PoolRead(pool).slot0();
        (params.tickLower, params.tickUpper) = rangeAround(tick, spec.fee);
        uint256 tokenAmount = Math.mulDiv(pairAmount * 2, _wholeToken(spec.decimals), spec.pairPerToken);
        bool tokenFirst = token < pair;
        (params.token0, params.token1) = tokenFirst ? (token, pair) : (pair, token);
        (params.amount0Desired, params.amount1Desired) =
            tokenFirst ? (tokenAmount, pairAmount) : (pairAmount, tokenAmount);
        params.fee = spec.fee;
        params.recipient = msg.sender;
        params.deadline = block.timestamp + 1 hours;
    }

    function _wholeToken(uint8 decimals) private pure returns (uint256) {
        return 10 ** decimals;
    }

    /// @dev Rounds `tick` down to a multiple of `spacing`, toward negative infinity.
    function _floorTick(int24 tick, int24 spacing) private pure returns (int24) {
        int24 remainder = tick % spacing;
        if (remainder < 0) remainder += spacing;
        return tick - remainder;
    }
}
