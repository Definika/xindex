// SPDX-License-Identifier: BUSL-1.1
pragma solidity 0.8.28;

import {Listings} from "./Listings.sol";
import {MainnetAddresses} from "./MainnetAddresses.sol";

/// @notice The Base contracts the deploy and listing scripts use for the Base deployment (`docs/design/base.md`): the tokens its indexes may hold, each with its trust
///         tier, the mint currencies and Uniswap's contracts there. This is the only copy: `DeployChecks`,
///         `ConfigureWeighted` and `CheckToken` read it on chain 8453, and `test/fork/BaseAddresses.fork.t.sol` checks
///         it on chain (tokens by symbol and decimals, each bridged copy by the Ethereum token and the bridge it
///         names, the router, the PoolManager and the V3 factory by their runtime code). Each token's Pyth feed
///         is in `PriceFeeds`. Every address here was read on chain 8453, at block 60,490,874, and Coinbase's coins and
///         stocks after it, every stock at block 68,156,651 (`docs/design/coinbase-on-base.md`, section 10).
/// @dev The list follows the owner's rules: the coins issued on Base itself, each coin of Ethereum's
///      list whose copy Base's own bridge mints, proven on chain, and every coin and stock Coinbase issues on Base. Proven means three readings: the copy's `remoteToken()`
///      is the coin's address in `MainnetAddresses`, its `bridge()` is Base's standard bridge ({STANDARD_BRIDGE}),
///      and on Ethereum the other half of that bridge ({L1_STANDARD_BRIDGE}) holds the copy's backing
///      (`deposits(remote, copy)`, at or above the copy's supply on Base for every one listed).
///      - Thirteen coins pass: UNI, AAVE, MORPHO, FET, CRV, VIRTUAL, PENDLE, PEPE, GRT, COMP, SNX, 1INCH and RSR.
///      - SHIB and EIGEN have a balance in the bridge on Ethereum and no copy was found for them: not listed.
///      - LINK on Base is Chainlink's own cross-chain token, not the bridge's copy: not listed.
///      - No Ondo stock is listed: Ondo's tokens are on Ethereum's and BNB Chain's lists. Backed's wrapper factory
///        has deployed four wrappers of its older tokens here (wbCOIN, wbMSTR, wbNVDA, wbTSLA), which no list holds:
///        no Pyth feed names their tokens.
///      - The stocks are every stock token Base's own asset list names (`https://www.base.org/assets`, read from the
///        `/api/stocks` it loads), 478 of them, all Coinbase's, each read on chain: a B20 precompile answering its
///        ticker as its symbol, eight decimals and a `multiplier()`. Pyth has a feed for the share of 265 of them; the
///        other 213 are listed with none, so no index holds one until the owner sets its feed (`NoPriceFeed`).
///        cbBTC is listed with the other Coinbase Wrapped coins.
library BaseAddresses {
    /// @notice Base's chain id.
    uint256 internal constant CHAIN_ID = 8453;
    /// @notice How many coins the list names.
    uint256 internal constant COUNT = 500;
    /// @notice How many of them are copies Base's bridge mints of coins on Ethereum's list.
    uint256 internal constant BRIDGED = 13;
    /// @notice How many of them are Coinbase Wrapped coins.
    uint256 internal constant CB_COINS = 6;
    /// @notice How many of them are Coinbase's stock tokens: every one Base's asset list names.
    uint256 internal constant STOCKS = 478;
    /// @notice The decimals each stock token answers on Base's node, where alone it answers.
    uint8 internal constant STOCK_DECIMALS = 8;
    /// @notice The first eleven bytes every B20 token's address has: `0xb2`, then ten zero bytes.
    bytes11 internal constant B20_PREFIX = bytes11(bytes1(0xb2));
    /// @dev The bytes of a stock's address after the prefix, as {STOCK_SUFFIXES} holds them.
    uint256 private constant SUFFIX_BYTES = 9;
    /// @dev How far a word read at a suffix is shifted to leave the suffix alone: the word's other 23 bytes.
    uint256 private constant SUFFIX_SHIFT = 184;
    /// @dev A memory word, and the slot of Solidity's free memory pointer.
    uint256 private constant ONE_WORD = 0x20;
    uint256 private constant FREE_MEMORY_POINTER = 0x40;

    // ---------------------------------------------------------------------
    // Coins issued on Base, `Native`: ether wrapped as on Ethereum, and Aerodrome's AERO, minted by its own Minter
    // contract (`minter()`), which no bridge stands behind. On Ethereum AERO is held as Wormhole's copy of this token.
    // 18 decimals each.
    // ---------------------------------------------------------------------
    /// @dev "Wrapped Ether", symbol WETH, 18 decimals: the WETH9 predeploy every OP Stack chain has at this address.
    address internal constant WETH = 0x4200000000000000000000000000000000000006;
    /// @dev "Aero", symbol AERO, 18 decimals: the token of Aero, which Aerodrome and Velodrome launched as
    ///      (`docs/design/chain-venues.md`). Read from its verified
    ///      source (Sourcify, exact match): Solady's ERC-20 with no owner, pause, blocklist or proxy; only its
    ///      immutable `MINTER` mints, and only the voting escrow and the two migration contracts burn, each its own
    ///      balance. It replaced Aerodrome's AERO, `0x940181a94A35A4569E4529A3CDfB74e38FD98631`, which Aero's migration
    ///      converts one for one while its owner keeps it open; the Wormhole copy
    ///      on Ethereum's list is of that older token.
    address internal constant AERO = 0x3f5bF3EdAc59d650D8fDf9657a71F2f904A3a4Ee;

    // ---------------------------------------------------------------------
    // LayerZero's ZRO, `Bridged` as on Ethereum: the issuer's own omnichain token, at the address it has on every
    // chain, minted here on a message through LayerZero's endpoint (`endpoint()`), which its owner configures.
    // ---------------------------------------------------------------------
    /// @dev "LayerZero", symbol ZRO, 18 decimals.
    address internal constant ZRO = 0x6985884C4392D348587B19cb9eAAf157F13271cd;

    // ---------------------------------------------------------------------
    // Copies Base's standard bridge mints of coins on Ethereum's list, `Bridged`: a deposit into the bridge on
    // Ethereum mints the copy here and a withdrawal burns it, so each rests on that bridge and on Base's own
    // security, whose keys can upgrade both halves. Each names its Ethereum token ({remoteOf}) and the bridge;
    // 18 decimals each, as on Ethereum. MORPHO's is not the bridge factory's token: it answers `owner()`, which the
    // admission check reports.
    // ---------------------------------------------------------------------
    /// @dev Symbol UNI.
    address internal constant UNI = 0xc3De830EA07524a0761646a6a4e4be0e114a3C83;
    /// @dev Symbol AAVE.
    address internal constant AAVE = 0x63706e401c06ac8513145b7687A14804d17f814b;
    /// @dev Symbol MORPHO.
    address internal constant MORPHO = 0xBAa5CC21fd487B8Fcc2F632f3F4E8D37262a0842;
    /// @dev Symbol FET.
    address internal constant FET = 0x74F804B4140ee70830B3Eef4e690325841575F89;
    /// @dev Symbol CRV.
    address internal constant CRV = 0x8Ee73c484A26e0A5df2Ee2a4960B789967dd0415;
    /// @dev Symbol VIRTUAL. 498 million VIRTUAL sat in the bridge on Ethereum that day: the coin trades here.
    address internal constant VIRTUAL = 0x0b3e328455c4059EEb9e3f84b5543F74E24e7E1b;
    /// @dev Symbol PENDLE.
    address internal constant PENDLE = 0xA99F6e6785Da0F5d6fB42495Fe424BCE029Eeb3E;
    /// @dev Symbol PEPE.
    address internal constant PEPE = 0xB4fDe59a779991bfB6a52253B51947828b982be3;
    /// @dev Symbol GRT.
    address internal constant GRT = 0x0F4d237B09Cb37d207BA60353Dc254d4530D4dF1;
    /// @dev Symbol COMP.
    address internal constant COMP = 0x9e1028F5F1D5eDE59748FFceE5532509976840E0;
    /// @dev Symbol SNX.
    address internal constant SNX = 0x22e6966B799c4D5B13BE962E1D117b56327FDa66;
    /// @dev Symbol 1INCH.
    address internal constant ONEINCH = 0xc5fecC3a29Fb57B5024eEc8a2239d4621e111CBE;
    /// @dev Symbol RSR.
    address internal constant RSR = 0xaB36452DbAC151bE02b16Ca17d8919826072f64a;

    // ---------------------------------------------------------------------
    // Coinbase Wrapped coins, `Custodial`: Coinbase holds the coin and mints the token.
    // Five are issued on Base, each a proxy Coinbase upgrades, with a blocklist and a pause. cbETH is Base's bridge's
    // copy of Ethereum's cbETH (`0xBe9895146f7AF43049ca1c1AE358B0541Ea49704`), Coinbase's staked ether, whose value
    // rises against ether while every balance stays as it was.
    // ---------------------------------------------------------------------
    /// @dev "Coinbase Wrapped BTC", symbol cbBTC, 8 decimals.
    address internal constant CBBTC = 0xcbB7C0000aB88B473b1f5aFd9ef808440eed33Bf;
    /// @dev "Coinbase Wrapped Staked ETH", symbol cbETH, 18 decimals.
    address internal constant CBETH = 0x2Ae3F1Ec7F1F5012CFEab0185bfc7aa3cf0DEc22;
    /// @dev "Coinbase Wrapped XRP", symbol cbXRP, 6 decimals.
    address internal constant CBXRP = 0xcb585250f852C6c6bf90434AB21A00f02833a4af;
    /// @dev "Coinbase Wrapped DOGE", symbol cbDOGE, 8 decimals.
    address internal constant CBDOGE = 0xcbD06E5A2B0C65597161de254AA074E489dEb510;
    /// @dev "Coinbase Wrapped LTC", symbol cbLTC, 8 decimals.
    address internal constant CBLTC = 0xcb17C9Db87B595717C857a08468793f5bAb6445F;
    /// @dev "Coinbase Wrapped ADA", symbol cbADA, 6 decimals.
    address internal constant CBADA = 0xcbADA732173e39521CDBE8bf59a6Dc85A9fc7b8c;

    // ---------------------------------------------------------------------
    // Coinbase's stock tokens, `Custodial` (the same call): one token is a claim on shares Coinbase's custodian
    // holds, times the token's `multiplier()`, which a dividend raises while every balance stays as it was. 8
    // decimals each. Each is a B20 token: a precompile of Base at a fixed address, whose only code is the byte
    // 0xef. An EVM without Base's precompiles cannot execute one, Foundry's before v1.8.4 among them, so the fork
    // suite drives these on Base's own node (`test/fork/BaseStocks.fork.t.sol`), and `CheckToken` does not read
    // them. The issuer's roles can block an address, pause, and seize a balance no policy exempts. In the order Base's
    // asset list gives them. Pyth prices the share of 265; a stock without a feed is listed and held by no index
    // until the owner sets one, which `PriceFeeds` records as kind `None`.
    // ---------------------------------------------------------------------
    // The first ten, which the documentation and the tests name.
    /// @dev "NVIDIA Corporation", symbol NVDAc.
    address internal constant NVDAC = 0xb20000000000000000000078ee7ce2fE4908108C;
    /// @dev "Meta Platforms Inc.", symbol METAc.
    address internal constant METAC = 0xb2000000000000000000008bC8786B856E61707C;
    /// @dev "Apple Inc.", symbol AAPLc.
    address internal constant AAPLC = 0xb200000000000000000000C2e324d24d7eEcd1fb;
    /// @dev "Alphabet Inc.", symbol GOOGLc.
    address internal constant GOOGLC = 0xb2000000000000000000002D0BA3164cc74f58B7;
    /// @dev "Amazon.com Inc.", symbol AMZNc.
    address internal constant AMZNC = 0xb200000000000000000000d9192b6B456483C2E8;
    /// @dev "Microsoft Corporation", symbol MSFTc.
    address internal constant MSFTC = 0xB200000000000000000000Ab99cFa739E253872B;
    /// @dev "Strategy Inc.", symbol MSTRc.
    address internal constant MSTRC = 0xb2000000000000000000004884b426556b92883d;
    /// @dev "Sandisk Corporation", symbol SNDKc.
    address internal constant SNDKC = 0xb200000000000000000000397293Cb8cda9a10c5;
    /// @dev "Space Exploration Technologies Corp.", symbol SPCXc.
    address internal constant SPCXC = 0xb2000000000000000000007b9fcbd005511aCBd5;
    /// @dev "Tesla Inc.", symbol TSLAc.
    address internal constant TSLAC = 0xb2000000000000000000001e800a7f5189430cD0;

    /// @notice Every stock's address after B20's prefix, in the order Base's asset list gives them: nine bytes each,
    ///         on a line of its own with the stock's ticker and the name it answers on chain. {stocks} puts the prefix
    ///         back. The first ten are also named above.
    /// @dev Nine bytes of data, not an address in code: written out as code, each of the 478 cost about 27 bytes in
    ///      every script that lists them and as much again in {isStock}, some 23 KB of `ConfigureWeighted`.
    bytes internal constant STOCK_SUFFIXES = hex"78ee7ce2fe4908108c" // NVDAc, "NVIDIA Corporation"
        hex"8bc8786b856e61707c" // METAc, "Meta Platforms Inc."
        hex"c2e324d24d7eecd1fb" // AAPLc, "Apple Inc."
        hex"2d0ba3164cc74f58b7" // GOOGLc, "Alphabet Inc."
        hex"d9192b6b456483c2e8" // AMZNc, "Amazon.com Inc."
        hex"ab99cfa739e253872b" // MSFTc, "Microsoft Corporation"
        hex"4884b426556b92883d" // MSTRc, "Strategy Inc."
        hex"397293cb8cda9a10c5" // SNDKc, "Sandisk Corporation"
        hex"7b9fcbd005511acbd5" // SPCXc, "Space Exploration Technologies Corp."
        hex"1e800a7f5189430cd0" // TSLAc, "Tesla Inc."
        hex"4feb8d277dd14b08bb" // AALc, "American Airlines Group Inc."
        hex"cf36d05963a3e2205c" // AAOIc, "Applied Optoelectronics Inc"
        hex"b576d2d93de1e93c8e" // AAPc, "Advance Auto Parts, Inc."
        hex"045beafafbe0dc7664" // ABNBc, "Airbnb, Inc."
        hex"10718397aca876a20a" // ABSIc, "Absci Corporation"
        hex"d6351d2eb7ed29bf0b" // ABTc, "Abbott Laboratories"
        hex"8a494d531d88cf55d6" // ACHRc, "Archer Aviation Inc."
        hex"964eed57d188766e55" // ACIc, "Albertsons Companies, Inc."
        hex"bd0ea991ec5b5a8a03" // ACMRc, "ACM Research, Inc."
        hex"34533ed3961f222cd4" // ADBEc, "Adobe Inc."
        hex"c33e458d1f892a7917" // ADIc, "Analog Devices, Inc."
        hex"d227f83fe318931fc7" // ADMAc, "ADMA Biologics, Inc."
        hex"aa6470078cc929cf50" // ADSKc, "Autodesk, Inc."
        hex"1775bd17f2289de527" // AEHRc, "Aehr Test Systems"
        hex"6064f8ec027f042294" // AEOc, "American Eagle Outfitters, Inc."
        hex"896d4cf2f1866d9bce" // AFRMc, "Affirm Holdings, Inc."
        hex"72b5c2b2d18ee8a2a5" // AIc, "C3.ai, Inc."
        hex"476c5a355abe1a2794" // ALABc, "Astera Labs, Inc."
        hex"9b05748ece723cc6a6" // ALLc, "The Allstate Corporation"
        hex"11eea811eaedb29156" // ALNTc, "Allient Inc."
        hex"9c1a6794874ddab197" // AMATc, "Applied Materials, Inc."
        hex"db2eee4ed9679ca6b5" // AMBQc, "Ambiq Micro, Inc."
        hex"cd7e6b8042cb7c2bb5" // AMCc, "AMC Entertainment Holdings, Inc."
        hex"0d8ce462e99ee7a47b" // AMDc, "Advanced Micro Devices, Inc."
        hex"49d38a179c97e33381" // AMGNc, "Amgen Inc."
        hex"2c8b0e3d7ff26f81a0" // AMKRc, "Amkor Technology, Inc."
        hex"7c7088757cb3703648" // AMPXc, "Amprius Technologies, Inc."
        hex"33c413e9c60ca72224" // ANABc, "AnaptysBio, Inc."
        hex"e71d4e45d1421251cb" // ANETc, "Arista Networks, Inc."
        hex"19641b253b3e2c8a24" // ANFc, "Abercrombie & Fitch Co."
        hex"473f033036350312da" // ANNXc, "Annexon, Inc."
        hex"16e38fd364d271ba28" // ANTc, "Anthropic, PBC"
        hex"7cbdf8fa3861e51721" // APLDc, "Applied Digital Corporation"
        hex"06f910a0e7bbd3c168" // APPc, "AppLovin Corporation"
        hex"e649c3975da76d336d" // ARDXc, "Ardelyx, Inc."
        hex"26215d755356e5043f" // ARMc, "Arm Holdings plc"
        hex"9a939d1e9e1b909251" // ARQTc, "Arcutis Biotherapeutics, Inc."
        hex"2cd78d7c981e97c330" // ASSTc, "Strive, Inc."
        hex"b1a29cf17a1819288a" // ASTSc, "AST SpaceMobile, Inc."
        hex"cf62d7125cc77d2f96" // AURc, "Aurora Innovation, Inc."
        hex"d0d00a5e1f2d2eb61a" // AVAVc, "AeroVironment, Inc."
        hex"fc737aea6196ab5a4c" // AVGOc, "Broadcom Inc."
        hex"7cb36dd99e733e56c6" // AVTXc, "Avalo Therapeutics, Inc."
        hex"4cc3e96ceb78541d33" // AXONc, "Axon Enterprise, Inc."
        hex"9cfe164a21cb5a11c5" // AXPc, "American Express Company"
        hex"c6a2d6413925fc136f" // AXSMc, "Axsome Therapeutics, Inc."
        hex"a640ec8c1de0efb484" // AXTIc, "AXT Inc"
        hex"fd10d35a781efb5c2f" // BAc, "The Boeing Company"
        hex"e3e784cdf88df2959d" // BACc, "Bank of America Corporation"
        hex"747bffa52fe2c2510b" // BALLc, "Ball Corporation"
        hex"898ed394469db1845c" // BBAIc, "BigBear.ai Holdings, Inc."
        hex"935d115e89010e4e0c" // BBWIc, "Bath & Body Works, Inc."
        hex"675818e8a4aca737b0" // BCRXc, "BioCryst Pharmaceuticals, Inc."
        hex"da21e7163dc02c0616" // BEAMc, "Beam Therapeutics Inc."
        hex"16f9dfe862feba122b" // BEc, "Bloom Energy Corporation"
        hex"d2b7d9aee52f6c6bef" // BIDUc, "Baidu, Inc."
        hex"77bbd6469ecfe8c0b4" // BIIBc, "Biogen Inc."
        hex"ca7c6d1438e7245eb6" // BILIc, "Bilibili Inc."
        hex"5d391f5778c856a625" // BILLc, "BILL Holdings, Inc."
        hex"535fe96f18204bfd96" // BIRDc, "Smartbird, Inc."
        hex"082f7fea8f2ee8f438" // BJc, "BJ's Wholesale Club Holdings, Inc."
        hex"bc4d895df1eeed1d06" // BKSYc, "BlackSky Technology Inc."
        hex"4ec7c19212979672f9" // BLNKc, "Blink Charging Co."
        hex"ea2df44a307cab279c" // BMNRc, "BitMine Immersion Technologies, Inc."
        hex"8c1bad82fa061f818a" // BNCc, "BNB Standard Corporation"
        hex"3e5e2892158e25dd7b" // BOOTc, "Boot Barn Holdings, Inc."
        hex"fe850d3b1339314e46" // BOXc, "Box, Inc."
        hex"24170488e788cbbcb4" // BRK.Bc, "Berkshire Hathaway Inc. Class B"
        hex"1ecfaccd9047d3b544" // BROSc, "Dutch Bros Inc."
        hex"c36ce081dd09e86ca2" // BUDc, "Anheuser-Busch InBev SA/NV"
        hex"f9274fe22c626373f2" // BWc, "Babcock & Wilcox Enterprises, Inc."
        hex"645c1ec509e4261682" // BXc, "Blackstone Inc."
        hex"801830b13b8e493423" // BYNDc, "Beyond Meat, Inc."
        hex"84b031036e4dc7515b" // BZFDc, "BuzzFeed, Inc."
        hex"593460934fec1b43dc" // CADLc, "Candel Therapeutics, Inc."
        hex"f215e4c890cfb7176b" // CAKEc, "Cheesecake Factory Inc"
        hex"f32d61ba597eddfbfd" // CANc, "Canaan Inc."
        hex"5de7f2e0aca219c070" // CATc, "Caterpillar Inc."
        hex"1b6e407239eb31edcf" // CAVAc, "CAVA Group, Inc."
        hex"720133eedf525f93e2" // CBRSc, "Cerebras Systems Inc."
        hex"e359b2ca361e1905c9" // CCc, "The Chemours Company"
        hex"da9874b62b55e791b5" // CEGc, "Constellation Energy Corporation"
        hex"8f7ee7d4321cecf830" // CELCc, "Celcuity Inc."
        hex"4161b4168d03841511" // CELHc, "Celsius Holdings, Inc."
        hex"2451af655ae942308d" // CGNXc, "Cognex Corporation"
        hex"1ca01a48688ec7d3cc" // CHPTc, "ChargePoint Holdings, Inc."
        hex"a5e12a1842dfcdb118" // CHWYc, "Chewy, Inc."
        hex"8258e8647cea5f4a19" // CIENc, "Ciena Corporation"
        hex"690275843b6e246286" // CIFRc, "Cipher Digital Inc."
        hex"6e57824dafb1b66f21" // CLDXc, "Celldex Therapeutics, Inc."
        hex"bf75a42183508f2614" // CLFc, "Cleveland-Cliffs Inc."
        hex"55e63c4c1cdc6b7a36" // CLOVc, "Clover Health Investments, Corp."
        hex"fa63cfff5c794dbb95" // CLSKc, "CleanSpark, Inc."
        hex"3bd46dbde905508b16" // CMCSAc, "Comcast Corporation"
        hex"e4a60215e10d6d8c2b" // CMGc, "Chipotle Mexican Grill, Inc."
        hex"a8c925f62e6d194715" // COHRc, "Coherent Corp."
        hex"07b4fcc48e2d70dcc6" // COHUc, "Cohu, Inc."
        hex"837a87d5b129bf756e" // COLLc, "Collegium Pharmaceutical, Inc."
        hex"a1d16a625a68f38811" // COMPc, "Compass, Inc."
        hex"ec622942b76a2d3b21" // COPc, "ConocoPhillips"
        hex"7eccd52ceda8960c32" // CORTc, "Corcept Therapeutics Incorporated"
        hex"1aaa9010cd65f82c5e" // CORZc, "Core Scientific, Inc."
        hex"38e9982fe875b7e066" // CPNGc, "Coupang, Inc."
        hex"19f6e7c675b73c2e4d" // CRCLc, "Circle Internet Group Inc."
        hex"6432a3a7991e718dbb" // CRMc, "Salesforce, Inc."
        hex"386f243773d48a4be7" // CRMDc, "CorMedix Inc."
        hex"431a5c1e48e3b1d130" // CROXc, "Crocs, Inc."
        hex"cf9b4854beb312e351" // CRVSc, "Corvus Pharmaceuticals, Inc."
        hex"a0de75786c9f8fc58c" // CRWDc, "CrowdStrike Holdings, Inc."
        hex"f111184a74720787e6" // CRWVc, "CoreWeave, Inc."
        hex"15776ea82655c4f034" // CSCOc, "Cisco Systems, Inc."
        hex"ffb10718f880a48274" // CVNAc, "Carvana Co."
        hex"3bf350e420c13e431a" // CVXc, "Chevron Corporation"
        hex"bf391678bf2e38cedb" // DASHc, "DoorDash, Inc."
        hex"9bba9a926f19cff8e7" // DAVEc, "Dave Inc."
        hex"2c99976e240ed773e6" // DDOGc, "Datadog, Inc."
        hex"b85fff48d4a26c3145" // DECKc, "Deckers Outdoor Corporation"
        hex"50fe6d1ef35b02e8fd" // DELLc, "Dell Technologies Inc."
        hex"1bcf0441201d513fa5" // DHRc, "Danaher Corporation"
        hex"0bd75bf439a38bf7df" // DISc, "The Walt Disney Company"
        hex"428e3a3eebbb20692b" // DJTc, "Trump Media & Technology Group Corp."
        hex"8463bf2557b483abf9" // DKSc, "DICK'S Sporting Goods, Inc."
        hex"cc17eea8c9495e1499" // DNAc, "Ginkgo Bioworks Holdings, Inc."
        hex"5c41b0018612629072" // DNUTc, "Krispy Kreme, Inc."
        hex"05befa57b9b871e737" // DOCNc, "DigitalOcean Holdings, Inc."
        hex"8451db06977def7b3a" // DRIc, "Darden Restaurants, Inc."
        hex"238d18ceedc0d8ffb5" // DTEc, "DTE Energy Company"
        hex"a613d12deafbbb1db7" // DUOLc, "Duolingo, Inc."
        hex"8292436d44743bfd96" // DXCc, "DXC Technology Company"
        hex"808e9cca9ed8e4da61" // EATc, "Brinker International, Inc."
        hex"7578836b0ff7780eb4" // EBAYc, "eBay Inc."
        hex"6b7f6966ee0453e251" // ELFc, "e.l.f. Beauty, Inc."
        hex"fcd9c2a4ee4a2b5481" // EMRc, "Emerson Electric Co."
        hex"7a90b2d9ed101035a8" // ENPHc, "Enphase Energy, Inc."
        hex"bbc68170eb0b049e42" // ENVXc, "Enovix Corporation"
        hex"e6eeb25f3917454cc7" // EPAMc, "EPAM Systems, Inc."
        hex"e90b1ac2da02106417" // ESc, "Eversource Energy"
        hex"ba75b2046aad1c0a13" // ETSYc, "Etsy, Inc."
        hex"ad4ca95ce451578243" // EVERc, "EverQuote, Inc."
        hex"a396b64e3df80d5f0f" // EXELc, "Exelixis, Inc."
        hex"ce4f8fc7ba5ca0359b" // Fc, "Ford Motor Company"
        hex"3fa80315bfd87efed8" // FIGc, "Figma, Inc."
        hex"5a41bef59807119850" // FIGRc, "Figure Technology Solutions, Inc."
        hex"3ebe6a3a1df07db619" // FIGSc, "FIGS, Inc."
        hex"ee6fd7de967ea1a0dc" // FIZZc, "National Beverage Corp."
        hex"695b10dd3e1b0ea070" // FLNCc, "Fluence Energy, Inc."
        hex"4fc7a0c25178a0d633" // FLYc, "Firefly Aerospace Inc."
        hex"2756093a39e13e08c6" // FMCc, "FMC Corporation"
        hex"8c02be39ba2cbda822" // FOURc, "Shift4 Payments, Inc."
        hex"95528fb26ac48bda96" // FPSc, "Forgent Power Solutions, Inc."
        hex"b096f2f6021ac39617" // FSLRc, "First Solar, Inc."
        hex"ffada41c4ed20b8d0f" // FUBOc, "FuboTV Inc."
        hex"0199ae48796c61909e" // FUNc, "Six Flags Entertainment Corporation"
        hex"1e838d4beb66cf8fb7" // FWDIc, "Forward Industries, Inc."
        hex"5550e8506124236271" // GAMEc, "GameSquare Holdings, Inc."
        hex"bba79a25edfd4b66c0" // GAPc, "The Gap, Inc."
        hex"f5049c6a6f3a47348d" // GEc, "General Electric Company"
        hex"9c52748e1d1cbd5fd6" // GEMIc, "Gemini Space Station, Inc."
        hex"8310362a22b2f33304" // GERNc, "Geron Corporation"
        hex"acccfe56da68b19a0d" // GILDc, "Gilead Sciences, Inc."
        hex"c5c66837c8cebf2dfe" // GLUEc, "Monte Rosa Therapeutics, Inc."
        hex"8c06c1b3e7590ac982" // GLWc, "Corning Incorporated"
        hex"6de7888c3fffd803ac" // GLXYc, "Galaxy Digital Inc."
        hex"7790ed6e48e06ed935" // GMEc, "GameStop Corp."
        hex"f0e13d9c1cdfd211c8" // GPROc, "GoPro, Inc."
        hex"4637e5a787885c720d" // GRPNc, "Groupon, Inc."
        hex"7e032680bad472032f" // GSATc, "Globalstar, Inc."
        hex"a82a0c88dd258ed141" // GSc, "The Goldman Sachs Group, Inc."
        hex"264d3a9dea68aa6631" // GTc, "The Goodyear Tire & Rubber Company"
        hex"df14b76c292a32982d" // GTLBc, "GitLab Inc."
        hex"47a6edd44359f79a9e" // HALOc, "Halozyme Therapeutics, Inc."
        hex"b11c7e7295fe11fba7" // HDc, "The Home Depot, Inc."
        hex"d2a1ee1f57be718e71" // HEc, "Hawaiian Electric Industries, Inc."
        hex"43a599976181bcf336" // HIMSc, "Hims & Hers Health, Inc."
        hex"1faa7fa5ef4184ede5" // HOGc, "Harley-Davidson, Inc."
        hex"ab665a0775e19f0dc5" // HONc, "Honeywell International Inc."
        hex"6f944897540579d3f2" // HOODc, "Robinhood Markets, Inc."
        hex"d8aeccf70906ab125d" // HPEc, "Hewlett Packard Enterprise Company"
        hex"9a3602cf5d020afa98" // HPQc, "HP Inc."
        hex"3c5564b8161680c86d" // HRBc, "H&R Block, Inc."
        hex"f3049f4aa834b23b64" // HSAIc, "Hesai Group"
        hex"f327a373aa86ac86a8" // HSYc, "The Hershey Company"
        hex"2601c5c94f435da168" // HTZc, "Hertz Global Holdings, Inc."
        hex"2505cadf02c8a515ed" // HUBSc, "HubSpot, Inc."
        hex"6ee1c139a723872e09" // HUTc, "Hut 8 Corp."
        hex"fbc17101e786511a5e" // HYMCc, "Hycroft Mining Holding Corporation"
        hex"9db9ea88c3583b1ec8" // IBMc, "International Business Machines Corporation"
        hex"77d13d6c79b6c11c5a" // IBRXc, "ImmunityBio, Inc."
        hex"2dd78499a8d966bede" // IMMXc, "Immix Biopharma, Inc."
        hex"0ee7e0f15c17cfeaa7" // INBXc, "Inhibrx Biosciences, Inc."
        hex"a2fda6767891924f2d" // INCYc, "Incyte Corporation"
        hex"b387255897c96fa9b1" // INFQc, "Infleqtion, Inc."
        hex"f6b0417af5f52341fc" // INFYc, "Infosys Limited"
        hex"c72ef08aae0a18aacf" // INODc, "Innodata Inc."
        hex"f172eb345a07c963ea" // INSMc, "Insmed Incorporated"
        hex"4aff16039ba04bdfbc" // INTCc, "Intel Corporation"
        hex"989432cd85947ee845" // INTUc, "Intuit Inc."
        hex"58f143099d5f79b0ec" // IONQc, "IonQ, Inc."
        hex"1997390508a5617d47" // IONSc, "Ionis Pharmaceuticals, Inc."
        hex"828945c9970fe196b3" // IOTc, "Samsara Inc."
        hex"bd3b33215f594c3864" // IPGPc, "IPG Photonics Corporation"
        hex"bfeabea0524c94af03" // IRONc, "Disc Medicine, Inc."
        hex"7b4cae7584cdae2ee9" // IRWDc, "Ironwood Pharmaceuticals, Inc."
        hex"2f7bd112b645574214" // ISRGc, "Intuitive Surgical, Inc."
        hex"42cbbae483635c3774" // ITc, "Gartner, Inc."
        hex"b44f193b3ffdf17037" // JACKc, "Jack in the Box Inc."
        hex"64832d0d2d38e2f4fc" // JBLUc, "JetBlue Airways Corporation"
        hex"90658e3f9b29e2f5c2" // JNJc, "Johnson & Johnson"
        hex"fde956536a25725156" // JPMc, "JPMorgan Chase & Co."
        hex"a8fff5b07c6c45a5d2" // KDc, "Kyndryl Holdings, Inc."
        hex"dba9e310296c1066c0" // KLACc, "KLA Corporation"
        hex"a8f1c97d05a15e89e2" // KMBc, "Kimberly-Clark Corporation"
        hex"ffef181db6dc5ed6a3" // KOc, "The Coca-Cola Company"
        hex"a63e35e673e3776b88" // KODKc, "Eastman Kodak Company"
        hex"584316b78ae62565fd" // KOPNc, "Kopin Corporation"
        hex"a70e43dff7acc203b0" // KRMNc, "Karman Holdings Inc."
        hex"105a1f43ff3605c5de" // KSSc, "Kohl's Corporation"
        hex"e47c019ec313aad347" // KTOSc, "Kratos Defense & Security Solutions, Inc."
        hex"6b1e307720e41ea08c" // KURAc, "Kura Oncology, Inc."
        hex"81050ac3d4395df527" // LCIDc, "Lucid Group, Inc."
        hex"fab55ad3773f2c8ef1" // LEUc, "Centrus Energy Corp."
        hex"db15c02e133a9dab99" // LFMDc, "LifeMD, Inc."
        hex"d61efd9f54a23ef9eb" // LIc, "Li Auto Inc."
        hex"eda6c2c6f11e0f838f" // LITEc, "Lumentum Holdings Inc"
        hex"f1a0f91e34892e4718" // LLYc, "Eli Lilly & Co"
        hex"c3e498043bb44e8cbf" // LOVEc, "The Lovesac Company"
        hex"34975347ff1848aab9" // LRCXc, "Lam Research Corporation"
        hex"989dc22d3656717734" // LULUc, "lululemon athletica inc."
        hex"674e1325dbdf06b309" // LUNRc, "Intuitive Machines, Inc."
        hex"d5c0393796e92fcab0" // LUVc, "Southwest Airlines Company"
        hex"ba4309e1e35bc09f54" // LWLGc, "Lightwave Logic, Inc."
        hex"05717baa337022c782" // LYFTc, "Lyft, Inc."
        hex"1347ccd9e83d5bf3e0" // LYVc, "Live Nation Entertainment, Inc."
        hex"e547f9dc9499d79625" // MANEc, "Veradermics, Incorporated"
        hex"a310e034e09186fb2d" // MARAc, "MARA Holdings, Inc."
        hex"d2f4cf2f7debb244bb" // MCDc, "McDonald's Corporation"
        hex"86fffb23cbfbb1f1d8" // MDBc, "MongoDB, Inc."
        hex"8d426f3543babee7bb" // MDGLc, "Madrigal Pharmaceuticals, Inc."
        hex"c7d6120c543159ac73" // MEDc, "Medifast, Inc."
        hex"09614107be6f562ba8" // MIRc, "Mirion Technologies, Inc."
        hex"ee36d68cba26e46c1a" // MIRMc, "Mirum Pharmaceuticals, Inc."
        hex"0da4a3bd919c4c4408" // MNKDc, "MannKind Corporation"
        hex"5bcde0a6926919fef9" // MNSTc, "Monster Beverage Corporation"
        hex"3958003d801724f9d3" // MPc, "MP Materials Corp."
        hex"241fe94fe97fcbf034" // MRKc, "Merck & Co., Inc."
        hex"e215e9b76ecba02468" // MRNAc, "Moderna, Inc."
        hex"ec3c4c7395cc609813" // MRVLc, "Marvell Technology, Inc."
        hex"ee80a37e1f888644b3" // MTNc, "Vail Resorts, Inc."
        hex"fd2f87532b90095211" // MUc, "Micron Technology Inc."
        hex"1bcf8e5022d7f61919" // MVISc, "MicroVision, Inc."
        hex"be12213c22be20bd15" // NCNOc, "nCino, Inc."
        hex"5b1e5ad3c6aeabeddd" // NDSNc, "Nordson Corporation"
        hex"3aa0410688baf4da88" // NEMc, "Newmont Corporation"
        hex"7c92881e458338b34d" // NEXTc, "NextDecade Corporation"
        hex"58b8c947e44011dfe6" // NFLXc, "Netflix Inc"
        hex"2d2b5dc53c61f1ba06" // NIOc, "NIO Inc."
        hex"71f6c75c5892b09beb" // NKEc, "NIKE, Inc."
        hex"9b6d9e39d1667cabe1" // NKTRc, "Nektar Therapeutics"
        hex"5d6afb89705cd203ea" // NNc, "NextNav Inc."
        hex"69d694d397b9388dac" // NNEc, "NANO Nuclear Energy Inc."
        hex"c5b17c065e5378d2a5" // NOCc, "Northrop Grumman Corporation"
        hex"5ac674f707e357409c" // NOKc, "Nokia Corporation"
        hex"82cd2c7801305808df" // NOWc, "ServiceNow, Inc."
        hex"8ce554342c043602a4" // NRGc, "NRG Energy, Inc."
        hex"3ac3d02891f0fc785e" // NRGVc, "Energy Vault Holdings, Inc."
        hex"e6d729a9705303bd2b" // NTAPc, "NetApp, Inc."
        hex"54a4a3659b55272125" // NTLAc, "Intellia Therapeutics, Inc."
        hex"0de6a780902db4ec09" // NUVBc, "Nuvation Bio Inc."
        hex"c597c476fcf9aed3a8" // NVAXc, "Novavax Inc"
        hex"8d5328e9208773dc58" // NVOc, "Novo Nordisk A/S"
        hex"2a0ec8f8861ce98983" // NVTSc, "Navitas Semiconductor Corporation"
        hex"9188edfd2fcc8cc81e" // OKLOc, "Oklo Inc."
        hex"2570652530a5e0f771" // OKTAc, "Okta, Inc."
        hex"97ca7d4003399c67e6" // OLLIc, "Ollie's Bargain Outlet Holdings, Inc."
        hex"e27ee68303d79914f1" // OLMAc, "Olema Oncology, Inc."
        hex"178d4c37485ea47ef6" // OMERc, "Omeros Corporation"
        hex"85367ee92c15b5f613" // ONc, "ON Semiconductor Corporation"
        hex"e7137ca231c5e35f25" // ONDSc, "Ondas Inc."
        hex"d8e05c498d81d2ee89" // ONTOc, "Onto Innovation Inc."
        hex"3086b1355bd43e25da" // OPADc, "Offerpad Solutions Inc."
        hex"259694b27bf052e7d7" // OPENc, "Opendoor Technologies Inc."
        hex"2a3e91e59ffc3ced94" // OPNWc, "OpenWorld, Inc."
        hex"fe6b283199e6bd432d" // OPRAc, "Opera Limited"
        hex"347afba223d7b6b63c" // ORCLc, "Oracle Corporation"
        hex"314b9f5f580168766a" // OUSTc, "Ouster, Inc."
        hex"b1e11478cdd89ef7b2" // OWLc, "Blue Owl Capital Inc."
        hex"8b934a18e189efe90f" // PANWc, "Palo Alto Networks, Inc."
        hex"6d02167c4864e72bd2" // PATHc, "UiPath, Inc."
        hex"eda6af31fc74a03054" // Pc, "Everpure, Inc."
        hex"796c05dd2536c7f91c" // PCTc, "PureCycle Technologies, Inc."
        hex"ac0b2fac555d4bf264" // PCVXc, "Vaxcyte, Inc."
        hex"c8a7223510467d8563" // PDDc, "PDD Holdings Inc."
        hex"ef65afe26a07bab24e" // PENGc, "Penguin Solutions, Inc."
        hex"6d1bc7faa266eb099d" // PEPc, "PepsiCo, Inc."
        hex"18fe7ec7d6dfeeb528" // PFEc, "Pfizer Inc"
        hex"c25611c4bda138d298" // PGc, "The Procter & Gamble Company"
        hex"b5d38f253f432df018" // PHATc, "Phathom Pharmaceuticals, Inc."
        hex"1dfd8c413ecd6ec630" // PINSc, "Pinterest, Inc."
        hex"87d144f2c70cd1a5f6" // PLAYc, "Dave & Buster's Entertainment, Inc."
        hex"cb6b2f4e33f0471556" // PLc, "Planet Labs PBC"
        hex"11b20aebe0bd567f1c" // PLNTc, "Planet Fitness, Inc."
        hex"7d16372840df4dabbe" // PLTRc, "Palantir Technologies Inc."
        hex"c6dbae193c95c4e056" // PLUGc, "Plug Power Inc."
        hex"8fc2a8c23cf5937b66" // PMc, "Philip Morris International Inc."
        hex"60b0b6e14c9bbd1939" // PRAXc, "Praxis Precision Medicines, Inc."
        hex"a0390525880c1ac72b" // PRc, "Permian Resources Corporation"
        hex"351bd76098b359ada8" // PRMEc, "Prime Medicine, Inc."
        hex"a071d80fa5b480c448" // PSc, "Pershing Square Inc."
        hex"ee08e8330c9bd8de2a" // PTGXc, "Protagonist Therapeutics, Inc."
        hex"9272a491812842aa84" // PTONc, "Peloton Interactive, Inc."
        hex"e1b0b17fd671771813" // PUMPc, "ProPetro Holding Corp."
        hex"65ca0f772a5502e976" // PURRc, "Hyperliquid Strategies Inc"
        hex"450ad3abe5d4846c6e" // PYPLc, "PayPal Holdings, Inc."
        hex"68987dacde1db79cd4" // PZZAc, "Papa John's International, Inc."
        hex"0d46361d597f543d06" // QBTSc, "D-Wave Quantum Inc."
        hex"5672d78eff30d24665" // QCOMc, "Qualcomm Incorporated"
        hex"3963c3beaa3eba9bfc" // QNTc, "Quantinuum Inc."
        hex"bd938fa95e3e20c5a1" // QSc, "QuantumScape Corporation"
        hex"ca425ab42e07c35bc3" // QUBTc, "Quantum Computing Inc."
        hex"426663e7212288fa97" // QUITc, "Achieve Life Sciences, Inc."
        hex"0cd31253817b36f88a" // QXOc, "QXO, Inc."
        hex"5bd7ae89b9e6189bb5" // RBLXc, "Roblox Corporation"
        hex"b6354bc256dbcd93a8" // RBRKc, "Rubrik, Inc."
        hex"a67c3271f0584f6c1d" // RCATc, "Red Cat Holdings, Inc."
        hex"66242d4067724cb7a1" // RDDTc, "Reddit, Inc."
        hex"cd7dfaef0423f1f103" // RDWc, "Redwire Corporation"
        hex"211a2ed33fad95b0b3" // REALc, "The RealReal, Inc."
        hex"6377b3c06a3e3e9ae5" // REGNc, "Regeneron Pharmaceuticals, Inc."
        hex"c22fff2785bb27b39a" // RGTIc, "Rigetti Computing, Inc."
        hex"80bae0f654b5cc762c" // RHc, "RH"
        hex"966cbe5b99be9b981a" // RIGLc, "Rigel Pharmaceuticals, Inc."
        hex"bd0c7627b663c581a6" // RIOTc, "Riot Platforms, Inc."
        hex"3e4249c65bd6c037d9" // RIVNc, "Rivian Automotive, Inc."
        hex"e8e50cbbb9a3861a3c" // RKLBc, "Rocket Lab Corporation"
        hex"000d3176ee4af1102d" // RKTc, "Rocket Companies, Inc."
        hex"cfc4750e6edba676e2" // RLAYc, "Relay Therapeutics, Inc."
        hex"9a011b0f3d531e045a" // RMBSc, "Rambus Inc."
        hex"252c42b75f49dacf59" // ROKc, "Rockwell Automation, Inc."
        hex"4aa2b559ca0a0bbf5d" // ROOTc, "Root, Inc."
        hex"20790305a981e88a67" // RRc, "Richtech Robotics Inc."
        hex"e6eb8a05d09d73dad5" // RTXc, "RTX Corporation"
        hex"0f28146eb28ea2835b" // RUMc, "RUM Group Inc."
        hex"b1b9200405fb52a8cf" // RUNc, "Sunrun Inc."
        hex"501ef81f911eb57656" // RXRXc, "Recursion Pharmaceuticals, Inc."
        hex"604233ec314d321265" // RXTc, "Rackspace Technology, Inc."
        hex"5f70980a7864da6fa6" // SAILc, "SailPoint, Inc."
        hex"e410ae30abdda3aee0" // SAMc, "The Boston Beer Company, Inc."
        hex"bc043cf5053540a588" // SANAc, "Sana Biotechnology, Inc."
        hex"17bb66e9301e913a99" // SANc, "Banco Santander, S.A."
        hex"da6f64c306234127e0" // SAPc, "SAP SE"
        hex"559ec0bedaacf436ea" // SBETc, "Sharplink, Inc."
        hex"c3de197eac6faa1e64" // SBUXc, "Starbucks Corporation"
        hex"8cae79b36e9269eb86" // Sc, "SentinelOne, Inc."
        hex"3088798f6d0722aaac" // SEc, "Sea Limited"
        hex"1a114de6d32433f3c0" // SERVc, "Serve Robotics Inc."
        hex"0c1f8acd3c4496a762" // SEZLc, "Sezzle Inc."
        hex"b57f99acec3a7490d0" // SGc, "Sweetgreen, Inc."
        hex"5c16dd6f675bf8ceb7" // SHAKc, "Shake Shack Inc."
        hex"0d9947c759429e7fe5" // SHAZc, "SharonAI Holdings Inc."
        hex"2b9ac07a0544688079" // SIDUc, "Sidus Space, Inc."
        hex"187f7071d6e321a7d2" // SKHYc, "SK hynix Inc."
        hex"a21b5ae62fea392b73" // SKYDc, "Skydance Corporation"
        hex"df3eb2af7316b29122" // SLDPc, "Solid Power, Inc."
        hex"0c431e2a7c0ce7ea31" // SLSc, "SELLAS Life Sciences Group, Inc."
        hex"dd40740e9c445e211b" // SMc, "SM Energy Company"
        hex"65f11d53a1e442bb84" // SMCIc, "Super Micro Computer, Inc."
        hex"bd5c201c8b3030efc2" // SMMTc, "Summit Therapeutics Inc."
        hex"1409f816682b7772b7" // SMPLc, "The Simply Good Foods Company"
        hex"978546fe604b8dcbc6" // SMRc, "NuScale Power Corporation"
        hex"0dce8fb127ada8c4b0" // SMTCc, "Semtech Corporation"
        hex"3f265ab1f74dd89ac0" // SNAPc, "Snap Inc."
        hex"5b8cece4a5f9306bb4" // SNDXc, "Syndax Pharmaceuticals, Inc."
        hex"4acdc9a922fcfbcc7f" // SNOWc, "Snowflake Inc."
        hex"f814b4666c2d70a670" // SOc, "The Southern Company"
        hex"1fab744de0b829eed1" // SOCc, "Sable Offshore Corp."
        hex"3ef37a7c863dc1482a" // SOFIc, "SoFi Technologies, Inc."
        hex"a26326a922ffa87f6c" // SONYc, "Sony Group Corporation"
        hex"2137743d4a01fe4e88" // SOUNc, "SoundHound AI, Inc."
        hex"ec3cd781acad151fdc" // SPBc, "Spectrum Brands Holdings, Inc."
        hex"d65c9253b025af8c56" // SPCEc, "Virgin Galactic Holdings, Inc."
        hex"abadf9b1fdb845db73" // SPHRc, "Sphere Entertainment Co."
        hex"964b7f3f335d7e70b5" // SRPTc, "Sarepta Therapeutics, Inc."
        hex"1ac12227a8ae0ef3ac" // STZc, "Constellation Brands, Inc."
        hex"96a4b561977b9cf205" // SVRAc, "Savara Inc."
        hex"3fe90a64263b7f9e74" // SWBIc, "Smith & Wesson Brands, Inc."
        hex"d154b5666b2d1e5a02" // SWKSc, "Skyworks Solutions, Inc."
        hex"47984ecae84db5fcf9" // SYMc, "Symbotic Inc."
        hex"e0b9460c97f38f412f" // TAPc, "Molson Coors Beverage Company"
        hex"c7ae77ba53222f80b0" // TDCc, "Teradata Corporation"
        hex"a49b5eed0c1cf792ba" // TDOCc, "Teladoc Health, Inc."
        hex"4217b9b4f6f6acb7b8" // TEAMc, "Atlassian Corporation"
        hex"d033253abb1104107b" // TEMc, "Tempus AI, Inc."
        hex"6bc65af32d24870a2d" // TERc, "Teradyne, Inc."
        hex"c715439d0cc5a8c67d" // TGTc, "Target Corporation"
        hex"3a67b9f116f25513d6" // TGTXc, "TG Therapeutics, Inc."
        hex"b8f841940325db6b2c" // TKOc, "TKO Group Holdings, Inc."
        hex"49b9fc3b3c8c9402ff" // TKRc, "The Timken Company"
        hex"aa0aa80f99c33081e1" // TMDXc, "TransMedics Group, Inc."
        hex"1f6b9c31e43560a924" // TNDMc, "Tandem Diabetes Care, Inc."
        hex"cd740c7a29afae38a4" // TNGXc, "Tango Therapeutics, Inc."
        hex"cf2593d5ffc13bd817" // TOSTc, "Toast, Inc."
        hex"2f12afa8f583b6ce85" // TRIPc, "Tripadvisor, Inc."
        hex"0a22ac22d031b657da" // TRONc, "Tron Inc."
        hex"8baf7bb82e4c37743f" // TTDc, "The Trade Desk, Inc."
        hex"7292d3d91c6b559058" // TTMIc, "TTM Technologies, Inc."
        hex"f720c26062bc3067da" // TTWOc, "Take-Two Interactive Software, Inc."
        hex"1efb895a436ef861c6" // TWLOc, "Twilio Inc."
        hex"a15628dcea6934ede0" // TWSTc, "Twist Bioscience Corporation"
        hex"879a74c76c73a27d71" // UAAc, "Under Armour, Inc."
        hex"cdbf3e786ff34dbe51" // UALc, "United Airlines Holdings, Inc."
        hex"cae20cb1446462e24c" // UBERc, "Uber Technologies, Inc."
        hex"902f48cba1f39149f7" // Uc, "Unity Software Inc."
        hex"285cb300d7e27da1ee" // UCTTc, "Ultra Clean Holdings, Inc."
        hex"3fc6f17c8b775bca78" // UIc, "Ubiquiti Inc."
        hex"349ef3aa93a0897476" // ULc, "Unilever Plc"
        hex"53d000bac95662d1e4" // ULTAc, "Ulta Beauty, Inc."
        hex"3ae0817c304acbb1de" // UMACc, "Unusual Machines, Inc."
        hex"c367d37d07150182a2" // UNHc, "UnitedHealth Group Incorporated"
        hex"8d84c0d360848dbbde" // UPSc, "United Parcel Service, Inc."
        hex"7a8a3ab2d3b319036d" // UPSTc, "Upstart Holdings, Inc."
        hex"d80d163781a37a20f6" // USARc, "USA Rare Earth, Inc."
        hex"9426b660396ebcf343" // USDEc, "StablecoinX Inc."
        hex"ebf10bd33ccb8e1ead" // UTHRc, "United Therapeutics Corporation"
        hex"63376b142c0764b489" // VALEc, "Vale S.A."
        hex"54b11fd279a4f7d4ef" // Vc, "Visa Inc."
        hex"30945cb9c538d0b326" // VCc, "Visteon Corporation"
        hex"ef7f9a89256fa06887" // VERAc, "Vera Therapeutics, Inc."
        hex"62f12d594ec5f0d9df" // VICRc, "Vicor Corporation"
        hex"4092621cfc02e8a521" // VIRc, "Vir Biotechnology, Inc."
        hex"979ef4dd6a001b58b1" // VKTXc, "Viking Therapeutics, Inc."
        hex"4f13a2441d3c82ee54" // VOYGc, "Voyager Technologies, Inc."
        hex"51b531471096c5caf6" // VPGc, "Vishay Precision Group, Inc."
        hex"ef8d64f65302ec1fb2" // VRDNc, "Viridian Therapeutics, Inc."
        hex"b2e8dba585b1ffb158" // VRTc, "Vertiv Holdings Co"
        hex"b92922f6d0c592a456" // VRTXc, "Vertex Pharmaceuticals Incorporated"
        hex"79dc24fe2fbd09110f" // VSTc, "Vistra Corp."
        hex"2af8913bdeef12ee0a" // VSTMc, "Verastem, Inc."
        hex"a9dabfd3f0c5f21304" // VSXYc, "Victoria's Secret & Co."
        hex"fec679b39992f67627" // VVVc, "Valvoline Inc"
        hex"3496c04fcfee6997e0" // WAYc, "Waystar Holding Corp."
        hex"89bc72c3e637a02adb" // Wc, "Wayfair Inc."
        hex"439057abbebd3164e6" // WDAYc, "Workday, Inc."
        hex"8fde21a1f5c69fec0b" // WDCc, "Western Digital Corporation"
        hex"44e3cd7a0e1028e57a" // WENc, "Wendy's Co"
        hex"c6f4b26bd2be77f18d" // WGSc, "GeneDx Holdings Corp."
        hex"6448a906e8942850fa" // WHRc, "Whirlpool Corporation"
        hex"281c973bf2555dd94b" // WINGc, "Wingstop Inc."
        hex"dfa6c77aea5329d187" // WKHSc, "Workhorse Group Inc."
        hex"8a7508619c717a7106" // WMTc, "Walmart Inc."
        hex"8df9bc22db1d7da2a5" // WOLFc, "Wolfspeed, Inc."
        hex"b5e07d13b2d68d60dd" // WOOFc, "Petco Health and Wellness Company, Inc."
        hex"e88efe88d8ade3f0da" // WRDc, "WeRide Inc."
        hex"d2f94f19aa759f4690" // WTIc, "W&T Offshore, Inc."
        hex"33be01089cf02a2025" // WUc, "The Western Union Company"
        hex"432a1d2bd864acec82" // WULFc, "TeraWulf Inc."
        hex"89221e238277d52515" // WWc, "WW International, Inc."
        hex"4bfc005c86bb282e68" // XNCRc, "Xencor, Inc."
        hex"65f7d0d6aac5fd4bfd" // XOMc, "ExxonMobil Holdings Corporation"
        hex"115bf2283265fb04db" // XXIc, "Twenty One Capital, Inc."
        hex"67c8c151f24e1c9924" // XYZc, "Block, Inc."
        hex"6454926ad8576dc50e" // YELPc, "Yelp Inc."
        hex"613c15f118df2b189b" // YETIc, "YETI Holdings, Inc."
        hex"3cdb2c0f94e4ebf605" // YOUc, "CLEAR Secure, Inc."
        hex"5c8324136de0f4134a" // YUMc, "YUM! Brands, Inc."
        hex"6c1c35e679f48af867" // ZBIOc, "Zenas BioPharma, Inc."
        hex"e2c4cb0f18b68cc776" // ZBRAc, "Zebra Technologies Corporation"
        hex"0e63b7b0b6bc5b9213" // ZMc, "Zoom Communications, Inc."
        hex"76a288b15b61ec78f6"; // ZSc, "Zscaler, Inc."

    // ---------------------------------------------------------------------
    // The mint currencies, never components: Circle's USDC, issued on Base, and the token that answers "Tether USD"
    // and USDT there, which is no copy of the standard bridge's (it names no bridge); who can mint it and replace
    // its code was not read, and is to be read before a deployment. Six decimals each, as on Ethereum.
    // ---------------------------------------------------------------------
    address internal constant USDC = 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913;
    address internal constant USDT = 0xfde4C96c8593536E31F229EA8f37b2ADa2699bb2;

    // ---------------------------------------------------------------------
    // The bridge the copies above name, and its other half on Ethereum, which holds their backing.
    // ---------------------------------------------------------------------
    /// @dev Base's L2StandardBridge, a predeploy: what every listed copy answers to `bridge()`.
    address internal constant STANDARD_BRIDGE = 0x4200000000000000000000000000000000000010;
    /// @dev Base's L1StandardBridge, on Ethereum: `deposits(remote, copy)` is the backing it holds for a copy.
    address internal constant L1_STANDARD_BRIDGE = 0x3154Cf16ccdb4C6d922629664174b904d80F2C35;

    // ---------------------------------------------------------------------
    // Uniswap on Base, and Aero, the chain's own DEX beside it for the zap and the builder
    // (`docs/design/chain-venues.md`). `CheckToken` reads Uniswap's depth alone. `DeployChecks` tells
    // chain 8453 by its chain id: Ethereum's and BNB Chain's router addresses both have code on Base, replays that
    // settle against nothing here.
    // ---------------------------------------------------------------------
    /// @dev Uniswap's Universal Router on Base, which routes both V3 and V4 pools; answers {POOL_MANAGER}.
    address internal constant UNIVERSAL_ROUTER = 0x6fF5693b99212Da76ad316178A184AB56D299b43;
    /// @dev Uniswap V4's PoolManager on Base, which the zap reads off the router.
    address internal constant POOL_MANAGER = 0x498581fF718922c3f8e6A244956aF099B2652b2b;
    /// @dev Uniswap V3's factory on Base, where `CheckToken` looks up a token's Uniswap pools.
    address internal constant UNISWAP_V3_FACTORY = 0x33128a8fC17869897dcE68Ed026d694621f6FDfD;
    /// @dev Aero's Metarouter, through which the zap and the builder reach Aero's pools. Aerodrome and Velodrome
    ///      launched as Aero on new contracts; the old Aerodrome router reaches only the old pools. Read
    ///      from its verified source (Sourcify, exact match; deployed at block 52,856,301) and from Aero's deployment
    ///      record (Dromos Labs' `metadex-public`, `deployment-addresses/metarouter-base.json`).
    address internal constant AERO_METAROUTER = 0x0fEf9e88A7b76BCDBF451780C6774FE32965Ee98;
    /// @dev Aero's concentrated-liquidity pool factory (`metadex-slipstream-public`, `cl-base.json`).
    address internal constant AERO_CL_FACTORY = 0x9CB220581b91b0C83223012FE69688b92aD07a76;
    /// @dev Aero's volatile basic-pool factory (`metadex-public`, `pools-base.json`).
    address internal constant AERO_VOLATILE_FACTORY = 0x8E6a9FCd1d638CC760Ffba397605Fe3355dE76D2;
    /// @dev Aero's stable basic-pool factory (`metadex-public`, `pools-base.json`).
    address internal constant AERO_STABLE_FACTORY = 0x78589E876edcEbdce72ee3436ab3c9AD3a7cEF2D;
    /// @dev Pyth's price contract, a proxy, through which the factory's `PythPrices` reads the price a fill is checked
    ///      against. A filler posts a fresh update to it in its own transaction. Read
    ///      on chain that day: it answers `priceFeedExists` for ETH/USD, and `DeployChecks` resolves it as it does the
    ///      router.
    address internal constant PYTH = 0x8250f4aF4B972684F7b336503E2D6dFeDeB1487a;

    /// @notice Every coin of the list: the two issued on Base, ZRO, the bridge's copies in the order Ethereum's list
    ///         holds their coins, the Coinbase Wrapped coins, then Coinbase's stocks.
    function all() internal pure returns (address[] memory tokens) {
        tokens = new address[](COUNT);
        tokens[0] = WETH;
        tokens[1] = AERO;
        tokens[2] = ZRO;
        tokens[3] = UNI;
        tokens[4] = AAVE;
        tokens[5] = MORPHO;
        tokens[6] = FET;
        tokens[7] = CRV;
        tokens[8] = VIRTUAL;
        tokens[9] = PENDLE;
        tokens[10] = PEPE;
        tokens[11] = GRT;
        tokens[12] = COMP;
        tokens[13] = SNX;
        tokens[14] = ONEINCH;
        tokens[15] = RSR;
        tokens[16] = CBBTC;
        tokens[17] = CBETH;
        tokens[18] = CBXRP;
        tokens[19] = CBDOGE;
        tokens[20] = CBLTC;
        tokens[21] = CBADA;
        address[STOCKS] memory stockTokens = stocks();
        for (uint256 i = 0; i < STOCKS; ++i) {
            tokens[BRIDGED + 3 + CB_COINS + i] = stockTokens[i];
        }
    }

    /// @notice Coinbase's stock tokens, the B20 precompiles no EVM without Base's own can execute: each the prefix
    ///         and its nine bytes of {STOCK_SUFFIXES}.
    function stocks() internal pure returns (address[STOCKS] memory list) {
        bytes memory suffixes = STOCK_SUFFIXES;
        uint256 prefix = uint160(bytes20(B20_PREFIX));
        // A static array has no length word: `list` is its first element. Each suffix is the top nine bytes of the
        // word it starts. The copy of the data is freed after, as nothing holds it: Solidity reads nine-byte items
        // out of memory only one byte at a time.
        // forge-lint: disable-next-line(inline-assembly)
        assembly ("memory-safe") {
            let from := add(suffixes, ONE_WORD)
            for { let i := 0 } lt(i, STOCKS) { i := add(i, 1) } {
                let suffix := shr(SUFFIX_SHIFT, mload(add(from, mul(i, SUFFIX_BYTES))))
                mstore(add(list, mul(i, ONE_WORD)), or(prefix, suffix))
            }
            mstore(FREE_MEMORY_POINTER, suffixes)
        }
    }

    /// @notice Whether `token` is one of Coinbase's stock tokens.
    /// @dev Every stock's address starts with B20's prefix, `0xb2` and ten zero bytes, so any other token is answered
    ///      at once; a B20 token is looked for among the nine-byte suffixes, whose copy is freed after, so a loop
    ///      over a list does not grow memory at each call.
    function isStock(address token) internal pure returns (bool found) {
        if (bytes11(bytes20(token)) != B20_PREFIX) return false;
        // The prefix was just compared: the nine bytes after it are what is left to look for.
        // forge-lint: disable-next-line(unsafe-typecast)
        uint256 suffix = uint72(uint160(token));
        bytes memory suffixes = STOCK_SUFFIXES;
        // The scan of {stocks}, stopping at the first match.
        // forge-lint: disable-next-line(inline-assembly)
        assembly ("memory-safe") {
            let at := add(suffixes, ONE_WORD)
            for { let end := add(at, mul(STOCKS, SUFFIX_BYTES)) } lt(at, end) { at := add(at, SUFFIX_BYTES) } {
                if eq(shr(SUFFIX_SHIFT, mload(at)), suffix) {
                    found := 1
                    break
                }
            }
            mstore(FREE_MEMORY_POINTER, suffixes)
        }
    }

    /// @notice Whether `token` is one of the Coinbase Wrapped coins.
    function isCoinbaseWrapped(address token) internal pure returns (bool) {
        return token == CBBTC || token == CBETH || token == CBXRP || token == CBDOGE || token == CBLTC || token == CBADA;
    }

    /// @notice The tier of a token in the list, as `Listings.tierOf` gives Ethereum's: `Native` for WETH and AERO,
    ///         `Bridged` for ZRO and every copy the bridge mints of a coin on Ethereum's list, `Custodial` for every
    ///         coin and stock Coinbase issues, cbETH among them though the bridge mints it, and `Unrecorded` for any
    ///         token off the list.
    function tierOf(address token) internal pure returns (Listings.Tier) {
        if (token == WETH || token == AERO) return Listings.Tier.Native;
        if (token == ZRO || remoteOf(token) != address(0)) return Listings.Tier.Bridged;
        if (isCoinbaseWrapped(token) || isStock(token)) return Listings.Tier.Custodial;
        return Listings.Tier.Unrecorded;
    }

    /// @notice The Ethereum token a listed copy of the bridge's names (`remoteToken()`), from `MainnetAddresses`;
    ///         zero for a token the bridge does not mint, the two issued on Base and ZRO among them.
    function remoteOf(address token) internal pure returns (address) {
        (address[BRIDGED] memory copies, address[BRIDGED] memory remotes) = bridged();
        for (uint256 i = 0; i < copies.length; ++i) {
            if (token == copies[i]) return remotes[i];
        }
        return address(0);
    }

    /// @notice The thirteen copies the bridge mints, each with the Ethereum token it names, in the list's order.
    function bridged() internal pure returns (address[BRIDGED] memory copies, address[BRIDGED] memory remotes) {
        copies = [UNI, AAVE, MORPHO, FET, CRV, VIRTUAL, PENDLE, PEPE, GRT, COMP, SNX, ONEINCH, RSR];
        remotes = [
            MainnetAddresses.UNI,
            MainnetAddresses.AAVE,
            MainnetAddresses.MORPHO,
            MainnetAddresses.FET,
            MainnetAddresses.CRV,
            MainnetAddresses.VIRTUAL,
            MainnetAddresses.PENDLE,
            MainnetAddresses.PEPE,
            MainnetAddresses.GRT,
            MainnetAddresses.COMP,
            MainnetAddresses.SNX,
            MainnetAddresses.ONEINCH,
            MainnetAddresses.RSR
        ];
    }
}
