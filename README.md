# Xindex

[![CI](https://github.com/Definika/xindex/actions/workflows/test.yml/badge.svg)](https://github.com/Definika/xindex/actions/workflows/test.yml)
[![License: BUSL-1.1](https://img.shields.io/badge/License-BUSL--1.1-blue.svg)](LICENSE)

Xindex is a protocol for index tokens on Ethereum, BNB Chain and Base: three deployments of the same contracts that
share nothing, each holding its own chain's tokens
([`docs/design/bnb-chain.md`](docs/design/bnb-chain.md),
[`docs/design/base.md`](docs/design/base.md)). A wallet the factory's
owner approved creates an index of 2 to 200
listed assets at weights it chooses, and anyone can mint, redeem and trade it. Each index is an ERC-20 fully backed in
kind: minting deposits the basket and redeeming returns it. An auction brings an index back toward its weights: only
the factory's owner or guardian opens one, each start posting their quote, and anyone fills it. No contract reads a
price. A rebalance is judged on units, and is then held to the quote's prices, a check that can only refuse a fill
([`docs/design/rebalance.md`](docs/design/rebalance.md), section 10).

## How it works

- **Create, and buy.** `WeightedIndexFactory.createAndIssue` deploys an index, a clone of `WeightedHub`, with its own
  name, symbol, components and weights, and issues its first shares in the same call: creating an index is buying
  it. The basket is pulled from the creator, who approved the index's address, which `predictIndexAddress` gives,
  before it existed. `createIndex` creates one with no shares, for an index too wide for one transaction (the two
  together fit up to about 125 components). No contract compares a creation's units with its weights: that would
  need a price. Only a wallet the factory's owner approved can create (`setApprovedCreator`), and the team creates on
  the weights, at the app's prices. The components never change; the weights change only when the index's creator
  proposes new ones and 7 days pass (`proposeWeights`), and the units follow at the next rebalance. A partner takes
  over an index by its creator role, which moves to any account.
- **Mint and redeem.** `issue` takes each component in proportion to the shares minted, and `redeem` burns shares and
  pays the components out. No oracle sits on either path, so nothing can block an exit. `redeemSkipping` exits around a
  frozen component, which can be claimed later.
- **Trade with stablecoins.** `IndexZap` mints with USDC or USDT and burns to USDC or USDT in one transaction,
  through Uniswap's Universal Router (V3 and V4 pools) and, leg by leg, the chain's own DEX (PancakeSwap on BNB
  Chain, Aero on Base); a USDC permit spares the approval, so the mint is one
  transaction, signed after the permit itself. The two stablecoins are the only currencies, on each chain its own:
  no mint, burn, buy or sale takes ether. The one place ether enters is the
  factory's creation fee, zero until the owner sets one, which an approved creator pays when it creates an index.
  `BasketBuilder` does the same over several transactions for baskets too wide for one. `MintRequests` holds limit
  orders anyone can fill.
- **Rebalance.** Only the factory's owner or guardian starts a rebalance, and every start posts their quote: a price
  of theirs for each component, fixed for that proposal, and a tolerance (`startRebalance(keepMask, prices,
  tolerance)`). An index's first start waits its own interval (7 to 91 days) from its creation, and every later one a
  week from the last fill. After 2 hours of notice, a 4-hour auction lets any contract settle it. The executor names
  the units each component is to have, and the index accepts them only if their weighted gain clears a bar that halves
  every twelve minutes. The bar falls until some executor finds the trade worth making. One fill takes at most 20% of
  a component and at most doubles one, and never lowers the weighted product of the units, a constant-weight pool's
  invariant. A fill the units accept must then bring in, at the quote's prices, at least what it takes less the
  tolerance: so an executor bidding alone keeps at most the tolerance of what it trades, counted at prices fixed at
  the start, and the market's move since the start on top. Competition, filling earlier, returns the rest. An index
  whose owner and guardian post no quote does not rebalance; holders mint and redeem throughout.
- **Fees.** Creator and platform fees on mint and redeem, and an optional streaming fee, all paid in new shares. No fee
  moves a component.

```
                  createAndIssue(name, symbol, [{token, weight, units}, ...], params, shares, to)
   creator ──────────────────────────────────► WeightedIndexFactory ──CREATE2 clone───► WeightedHub (ERC-20)
                                               │ listings                             │ holds the basket
                                               │ (the owner's), guardian,             │ issue / redeem in kind
                                               │ registry                             │ redeemSkipping / claim
                                                                                      │
   owner or guardian ── startRebalance(keepMask, prices, tolerance) ────────────────► │ 2 hours of notice
   executor ── executeRebalance(newUnits, data) ────────────────────────────────────► │ gain ≥ bar(t), the quote, callback
                                                                                      │
   user ── mintWithToken(USDC) ──► IndexZap ── exactOutput swaps ──► Universal Router ─► V3 / V4
        ◄─ burnToToken(USDT)  ───     │      ◄─ exactInput swaps  ──                  │
                                      └──────── issue() / redeem() ───────────────────┘

   requester ── requestMint(USDC, minShares) ──► MintRequests ◄── fill(id) ── anyone holding shares
             ◄─ at least minShares ────────────   (escrow)    ── the USDC ──►
```

## Trust model

- No upgrades, no pause of redemptions, and no admin access to funds, to shares, or to an index's components. The
  one brake: the owner or guardian can pause the minting of new shares, on one index or on all, and only the owner
  lifts it. Redeeming, claims, transfers and rebalances never read it.
- No contract reads a price, so no feed can block an exit, misprice a mint or set the terms of a rebalance. A
  rebalance is judged on units first: on its weights an index cannot lose value to a fill, and off them a fill can
  take at most the index's distance from its weights. The quote the owner or guardian posts with each start then caps
  what a lone executor keeps at the tolerance of what it trades, counted at the quote's prices, which are fixed at the
  start, so a fill can cost the tolerance plus the market's move since (CA-M5). A quote can only refuse: one
  that is wrong, stale or hostile can stop its own proposal from filling and can let through no fill the units
  refuse. If the roles post no quote, the index does not rebalance, and holders redeem throughout.
- The owner, a Safe that needs at least 3 signatures, lists assets, approves which wallets may create an index and
  sets fees for new indexes, each at once. A listing and an approval are read at creation only: neither reaches an
  existing index.
- The owner and the guardian start every rebalance, each with their quote. The guardian can also cancel a rebalance
  or route one around a frozen asset. It moves no funds, and the owner can replace it through a 7-day delay it cannot
  block.

Every index holds, for each component `i`, at all times:

```
token_i.balanceOf(index) >= floor(totalSupply × units_i × scale / 1e36) + totalClaims[token_i]
```

## Contracts

| Contract | Role |
|---|---|
| [`WeightedIndexFactory`](src/WeightedIndexFactory.sol) | Lists assets, creates indexes, and holds the registry and the fee policy. |
| [`WeightedHub`](src/WeightedHub.sol) | The index token: issue, redeem, claims, fees and rebalancing. |
| [`WeightedMath`](src/WeightedMath.sol) | The rebalance settlement's arithmetic, shared by every index. |
| [`IndexZap`](src/IndexZap.sol) | Mints with USDC or USDT and burns to USDC or USDT in one transaction. |
| [`BasketBuilder`](src/BasketBuilder.sol) | The same over several transactions, for baskets of any size. |
| [`MintRequests`](src/MintRequests.sol) | Limit orders in USDC or USDT, escrowed until filled, cancelled or expired. |
| [`KeeperExecutor`](keeper/src/KeeperExecutor.sol) | The keeper bot's executor. It fills the auctions the owner and guardian start, and holds no role. |

## Deployments

**Ethereum:** not deployed yet. Mainnet follows an external audit.

**BNB Chain:** not deployed yet. Its address book, list and fork suite are built
(`script/BnbChainAddresses.sol`, `test/fork/BnbChainAddresses.fork.t.sol`); it follows the same audit.

**Base:** not deployed yet. Its address book, list and fork suites are built (`script/BaseAddresses.sol`,
`test/fork/BaseAddresses.fork.t.sol`, and `test/fork/BaseStocks.fork.t.sol` for Coinbase's stock tokens, which it
runs on Base's own node); it follows the same audit.

**Sepolia and Base Sepolia** (testnets) run this build, from `a2bb0ab`. On both, any wallet creates an index through
`OpenCreator`, a relay the owner approves (`script/testnet/OpenCreator.sol`), and takes its creator role with
`acceptCreator`; a mainnet keeps creation to the wallets its owner approves.

| Contract | Sepolia | Base Sepolia |
|---|---|---|
| WeightedIndexFactory | [`0x84475Ee634263A535A0Aa85B05FE2d6291d6E546`](https://sepolia.etherscan.io/address/0x84475Ee634263A535A0Aa85B05FE2d6291d6E546) | [`0x3541347212cc20603F6dBBC49da3fFfE75e12CB1`](https://sepolia.basescan.org/address/0x3541347212cc20603F6dBBC49da3fFfE75e12CB1) |
| IndexZap | [`0x0bA5daF951934D51D3AF97687c51F88A944fe8E1`](https://sepolia.etherscan.io/address/0x0bA5daF951934D51D3AF97687c51F88A944fe8E1) | [`0xf021fA4D07E217a005D331ed573bF8E4a2202E1F`](https://sepolia.basescan.org/address/0xf021fA4D07E217a005D331ed573bF8E4a2202E1F) |
| BasketBuilder | [`0xbD0d04b23Cd1013C590A08FE48Ca2f0681CB35a6`](https://sepolia.etherscan.io/address/0xbD0d04b23Cd1013C590A08FE48Ca2f0681CB35a6) | [`0x9E6df8aD499A9D60669bC07cA718576B10931523`](https://sepolia.basescan.org/address/0x9E6df8aD499A9D60669bC07cA718576B10931523) |
| MintRequests | [`0x2af006115F0FEaeb43347b5Ed8C4DaB5798EEFDc`](https://sepolia.etherscan.io/address/0x2af006115F0FEaeb43347b5Ed8C4DaB5798EEFDc) | [`0x6D09e467cBE890f958f35F1d787E027E11ED0954`](https://sepolia.basescan.org/address/0x6D09e467cBE890f958f35F1d787E027E11ED0954) |
| OpenCreator | [`0x0be9D62e6BD158e4af5eED86a93f790F2777c1bb`](https://sepolia.etherscan.io/address/0x0be9D62e6BD158e4af5eED86a93f790F2777c1bb) | [`0x6c915E755E5Be142f0a8ccc4367a748846a06533`](https://sepolia.basescan.org/address/0x6c915E755E5Be142f0a8ccc4367a748846a06533) |

`deployments/` records every address. The hub implementation, `WeightedMath`, the test tokens, the owner and guardian,
the earlier Sepolia deployments and how to use them are in [docs/deployment.md](docs/deployment.md).

## Getting started

Requires [Foundry](https://book.getfoundry.sh/getting-started/installation).

```bash
git clone --recurse-submodules https://github.com/Definika/xindex.git
cd xindex
forge build
forge test
```

Coverage, fork tests against mainnet, static analysis and the keeper's tests are in
[docs/development.md](docs/development.md).

## Repository structure

```
src/                 the protocol's contracts, their interfaces and libraries
test/                unit, fuzz, invariant and regression tests; test/fork/ runs against mainnet
script/              deployment, listing and token-check scripts; script/testnet/ the test markets, the open-creation relay and the testnet deploy
abi/                 the ABIs apps decode with
keeper/              the auction keeper: a bot, its executor contract and the restock service
docs/                integration, deployment and development guides; docs/design/ holds the design records
audits/              review reports, the records of what each redesign retired, and the external audit package
```

## Documentation

- [ARCHITECTURE.md](ARCHITECTURE.md): the contracts in depth, from the settlement math to gas.
- [Integration](docs/integration.md): how each flow works and what an app must get right.
- [Known limitations](docs/known-limitations.md): what the contracts do not protect against.
- [Assets](docs/assets.md): the listing policy, the asset list and the labels an app must show.
- [Design decisions](docs/decisions.md), and what is not built yet.
- [Deployment](docs/deployment.md): deploying, operating, and the Sepolia and Base Sepolia test deployments.
- [Development](docs/development.md): building, testing and CI.
- [Keeper](keeper/README.md): running the auction keeper.
- [Changelog](CHANGELOG.md): the version history and every decision.

## Security

Xindex has been reviewed internally and red-teamed, and every finding is fixed or documented. It has not been audited
externally yet; that comes before any mainnet deployment. See [SECURITY.md](SECURITY.md) for the reviews and for how to
report a vulnerability.

## License

Business Source License 1.1, see [LICENSE](LICENSE): non-production use is free, running the keeper against our
deployments and integrating with them is granted, and the code becomes MIT on 2030-10-28. The interfaces under
`src/interfaces` are MIT now. Files copied from Wormhole and Uniswap keep their own licenses, listed in
[NOTICE](NOTICE).
