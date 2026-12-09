# Deployment

How to deploy Xindex, operate it once deployed, and use the Sepolia test deployment.

## Deploy

Nothing below has been run on a mainnet yet. The scripts as they now are run in `test/Scripts.t.sol` and
`test/ConfigureWeighted.t.sol`; no end-to-end run on an anvil fork has been made of the current build, where every
rebalance is the owner's or guardian's and carries their quote. Never put a private key in `.env`. Import the deployer
key once into an encrypted keystore, or use a hardware wallet with `--ledger`:

```bash
cast wallet import deployer --interactive
cp .env.example .env   # fill MAINNET_RPC_URL, OWNER (a Safe on mainnet) and GUARDIAN
source .env
```

`DeployWeighted` deploys `WeightedIndexFactory` with the owner, `OWNER`, and the guardian's Safe, `GUARDIAN`, as its
guardian. It first deploys `WeightedMath`, which the factory takes at construction, and the factory's constructor deploys
the `WeightedHub` implementation every index is a clone of. The script then deploys the zap, the basket builder and `MintRequests` for that factory. It runs once on each
chain, Ethereum, BNB Chain and Base, each with that chain's own owner Safe and guardian's Safe. Listings follow
through the factory's timelock.

On BNB Chain the same commands run against a BNB Chain RPC, with `V5_WHITELIST=bnb` for the listings and `CHECK=bnb`
for the admission check. The script resolves the router, USDC and USDT (the zap's and the builder's only currencies,
there as on Ethereum) from `script/BnbChainAddresses.sol` and refuses any other address, gives the zap and the
builder PancakeSwap's Infinity Universal Router as the chain's own DEX beside Uniswap (from the book alone), and it
holds the owner to the same Safe rules as on Ethereum. Before a first run there: the two Safes on BNB Chain, the
source reading of the thirteen coins, and
`BNB_RPC_URL=... forge test --match-path 'test/fork/BnbChainAddresses.fork.t.sol'` passing on an archive RPC
([`docs/design/bnb-chain.md`](design/bnb-chain.md)).

On Base the same commands run against a Base RPC, with `V5_WHITELIST=base` and `CHECK=base`. The script tells Base by
its chain id, 8453, and by nothing else, since Ethereum's and BNB Chain's router addresses both have code there; it
resolves the router, USDC and USDT from `script/BaseAddresses.sol`, refuses any other address, gives the zap and the
builder Aero's Metarouter and its three pool factories as the chain's own DEX (from the book alone), and holds the owner
and the guardian to the same Safe rules. Before a first run there: the two Safes on Base, a reading of who mints
Base's USDT and can replace its code, and
`BASE_RPC_URL=... forge test --match-path 'test/fork/BaseAddresses.fork.t.sol'` passing on an archive RPC
([`docs/design/base.md`](design/base.md)).

The factory reads no price and takes no price contract: it is built from its owner, its guardian and the math alone
(`WeightedIndexFactory(owner, guardian, math)`). `WeightedMath` is deployed first, on its own, since the factory's
init code has no room to embed it, and the factory's constructor deploys the hub's implementation with it. An index
rebalances through an auction only the owner or the guardian opens, each start posting their quote, judged on units
first and held to the quote after (`docs/design/rebalance.md`, section 10). A start carries its prices and no signed
update, so the guardian's Safe holds the role itself and sends every guardian call as an ordinary transaction:
`startRebalance(keepMask, prices, tolerance)` and `cancelRebalance(proposalId)` on an index, and
`cancelListing(token)`, `delist(token)` and `cancelGuardianChange()` on the factory. The owner's Safe starts and
cancels the same way. On Ethereum, BNB Chain and Base `DeployWeighted` refuses a guardian that is
not a Safe of at least two signatures (`MIN_GUARDIAN_THRESHOLD`): a key, a delegated account, any other contract or a Safe
of one signature reverts `GuardianMustBeASafe` or `GuardianThresholdTooLow` (CA-M4). A later guardian is proposed through `proposeGuardian` and takes the role
after `GUARDIAN_DELAY`, 7 days.

```bash
OWNER=<safe> GUARDIAN=<guardian> forge script script/DeployWeighted.s.sol --rpc-url mainnet --account deployer \
  --sender <deployer> --broadcast --verify
```

Always pass `--sender` with the signing key's address: without it the script's msg.sender is Foundry's default sender,
and on Ethereum the deploy refuses to run (RX-37). Never set a chain-id override (`--chain-id`, `FOUNDRY_CHAIN_ID`,
`chain_id` in `foundry.toml`): the mainnet checks key on chain 1 or on Ethereum's router having code, so an override
cannot switch them off against Ethereum's state (RX-23), but the run should not try. `OWNER` and `GUARDIAN` are required
and must differ. On a mainnet the owner must be a contract that is not an EIP-7702
delegated account, and a Safe must need at least three signatures (`MIN_OWNER_THRESHOLD`, the design's 3-of-5) and have
no enabled module, because a module acts as the Safe without signatures (keep it that way after deployment; the script
cannot see later changes). The guardian must not be the broadcasting key, which must hold no role; when the owner is a
Safe, neither the guardian nor the broadcasting key may be one of its signers, since the guardian is the owner's veto
(SA-06); a guardian Safe may share no signer with the owner's, and a Safe's enabled modules count as its signers
(RZ-24); and neither role may be a market contract: the router and the PoolManager everywhere, and on a mainnet also
every token and mint currency in the address book (CR-I37). `UNIVERSAL_ROUTER`, `USDC` and `USDT` default to
the address book's on chains 1, 56 and 8453 (`script/MainnetAddresses.sol`, `script/BnbChainAddresses.sol`,
`script/BaseAddresses.sol`), where any other value is rejected, and are required anywhere else; they are the script's
only market addresses, because the hub and factory depend on no Uniswap contract.

An owner that is a contract but not a Safe, such as a timelock, is refused on Ethereum unless `OWNER_IS_NOT_A_SAFE`
names it, set to the owner's own address (A7-08): the script cannot tell who signs for such an owner, so check that
yourself; the run logs its code hash. An acknowledgment left in `.env` from an earlier run names that run's owner and
acknowledges no other, and none lowers a Safe rule.

**Deployment record.** `forge script --broadcast` writes `broadcast/DeployWeighted.s.sol/<chain id>/run-latest.json`:
the git commit, each transaction with its init code, and the addresses. Broadcast from a clean, committed tree so the
recorded commit is the deployed source, add the addresses to the README's Deployments table (on a mainnet with `git add
-f`: `.gitignore` keeps chain-1 records out, because fork rehearsals keep chain id 1), and verify the source on the
explorer (`--verify` needs `ETHERSCAN_API_KEY`). The deploy log ends with the runtime code hashes of the factory, the
`WeightedHub` implementation, the zap, the basket builder and `MintRequests`: record them with the addresses, and
`DeployWeighted.checkDeployment(factory, zap, builder, requests)` re-reads them later (it also refuses a zap, a
builder or a `MintRequests` that does not point at that factory, a builder on another router or another DEX than
the zap's, a zap whose DEX is not the chain's book's, and an implementation
whose `FACTORY` is another). It logs the guardian's address as well; since the factory's guardian can change,
`checkDeployment` does not read it.

**The release record.** On chains 1, 56 and 8453 the script broadcasts only the build its five release hashes record:
`FACTORY_INITCODE_HASH`, whose init code embeds the implementation's, `MATH_INITCODE_HASH`,
`ZAP_INITCODE_HASH`, `BUILDER_INITCODE_HASH` and `REQUESTS_INITCODE_HASH`. Any other build reverts `BuildNotReleased`
(CF-5). `test_CF5_theReleaseHashesAreThisBuilds` fails until the five equal the build, and they are fixed at the
audited commit before a mainnet broadcast.

**Approving creators.** After the listings, the owner's Safe approves each wallet that creates indexes with
`setApprovedCreator(<wallet>, true)`. Nobody can create an index before: `createIndex` and `createAndIssue` from any
other wallet revert `CreatorNotApproved`, the owner and the guardian included. The approval takes effect at once, with no delay.

```bash
# the calldata of the Safe's transaction to the factory, value 0
cast calldata "setApprovedCreator(address,bool)" <wallet> true
# afterwards, from any account
cast call <factory> "isApprovedCreator(address)(bool)" <wallet>
```

On units alone an index created off its weights carries that distance from its first day and loses it to whoever fills
its auctions: on the exact model, one last-second fill takes 15.5% of a 50/50 index created 90/10 by value. No contract
compares a creation's units with its weights, which would need a price. The creator starts no auction, and every fill is
held to the quote the owner or guardian posts, so such a distance yields at most the quote's tolerance of what a fill
trades, counted at the quote's prices fixed at the start, plus the market's move since (CA-M5); the team creates on the
weights, at the app's prices. `createAndIssue` issues the index's first shares in the same call as its creation, the
basket pulled from the creator (`docs/integration.md`). The approval gate stays. It is read at creation and nowhere
else: withdrawing it (`setApprovedCreator(<wallet>, false)`) reaches no index that exists, it gives no power over funds,
and an index's creator role still moves to any account, approved or not (`transferCreator`, `acceptCreator`), which is
how a partner takes over an index the team made. The fee policy is zero until the owner sets one (`setFeePolicy`), and
it reaches only indexes created afterwards.

**The admission check** comes first: `script/CheckToken.s.sol` is read-only and prints one report per token for the
Safe's signers (transfers simulated on a fork, transfer hooks, admin powers and who holds them, Uniswap depth on
Ethereum, the supply), and refuses a token by the WBT rule. `docs/design/token-admission.md` records its
first run, on 43 coins; every coin of the list went through it on a fork before its listing.

```bash
CHECK=wide forge script script/CheckToken.s.sol --fork-url <mainnet rpc>
CHECK=<token,...> forge script script/CheckToken.s.sol --fork-url <any evm rpc>
```

**Listings** go through `script/ConfigureWeighted.s.sol`, or the equivalent calls through the Safe:
`proposeListing(token)` for each coin, and `execute` runs each once the 2-day delay has passed. A listing carries no
price feed. `V5_WHITELIST=default` is the first four coins of `script/Listings.sol` (WETH, WBTC, LINK and UNI)
and `V5_WHITELIST=wide` the rest, 414 in all; on BNB Chain `V5_WHITELIST=bnb` is that chain's 366, and on Base
`V5_WHITELIST=base` its 500. On Base the script cannot read Coinbase's stock tokens under the pinned
Foundry, which does not run Base's precompiles: it takes their decimals from `script/BaseAddresses.sol` and still
builds their proposals, and the factory reads the real decimals when each lands. Base's 500 listings are more than
one Safe transaction should carry in a block of 40M gas: propose them in parts, each part's addresses
comma-separated in `V5_WHITELIST`. Safe mode
labels each with its trust tier:

```bash
# owner is a key you hold (testnets and local forks only; a contract owner such as the mainnet Safe cannot sign, and
# propose then reverts with OwnerIsContract: use safe mode)
V5_MODE=propose V5_FACTORY=0x... V5_WHITELIST=<entries> V5_LIST=<tokens to list> \
  V5_USDC=<the deployment's USDC> V5_USDT=<its USDT> \
  forge script script/ConfigureWeighted.s.sol --rpc-url <rpc> --account <owner key> --sender <owner> --broadcast
# owner is a Safe: print the listing proposals as calldata to sign in the Safe app (nothing is broadcast);
# V5_LIST=all on the launch run only, and unset on every later run
V5_MODE=safe V5_FACTORY=0x... V5_WHITELIST=default V5_LIST=all forge script script/ConfigureWeighted.s.sol --rpc-url mainnet
# 2 to 9 days later, from any account: execute every due listing
V5_MODE=execute V5_FACTORY=0x... V5_WHITELIST=default forge script script/ConfigureWeighted.s.sol --rpc-url mainnet --account deployer --sender <any account> --broadcast
```

`V5_MODE` is one of `propose`, `safe`, `execute` and `status`. `V5_WHITELIST` is `default` or `wide` (chain 1 only,
`ListOffItsChain` elsewhere), `bnb` (chain 56 only, where the script refuses that deployment's own USDT and USDC as
components, 18 decimals each), `base` (chain 8453 only), or comma-separated token addresses, and a list that names a
token twice reverts
`DuplicateEntry` (RT-24). Propose and safe mode never propose the
deployment's mint currencies as components: `V5_USDC` and `V5_USDT`, the `USDC` and `USDT` given to `DeployWeighted`,
required off Ethereum; on Ethereum the address book's, where nothing else is accepted (A7-22).

- **Propose and safe** propose a listing for each entry that is not listed and has no live proposal, skipping with the
  reason logged: a token never listed unless `V5_LIST` names it (`V5_LIST=all` for every entry), a delisted token
  unless `V5_RELIST` names it, a token with a listing already pending, and any entry outside the policy the script can
  check (a token with code and 6 to 18 decimals, no mint currency). Safe mode applies the same checks, because a Safe
  batch sends every proposal in one transaction and one the factory refuses takes the rest down with it (CR-I38).
  Nothing on chain records that the guardian cancelled a first listing, so leave `V5_LIST` unset on a routine run and
  a cancelled listing stays cancelled until the operator names it again (RT-06); a first listing that expired
  unexecuted is proposed again without it (RX-39). Safe mode labels each proposal with the token's symbol (a symbol
  that is not an ABI string shows as `?`, RT-25), its tier and its address: check the address against the coin before
  signing.
- **Execute** never proposes. It runs every due listing of the list, and logs why a pending one was left: not ready,
  or expired.
- **Status** is read-only: for every token, whether it is listed, and any pending listing with its window.

In the Safe app, a safe mode's output becomes one Transaction Builder batch: each calldata line is one transaction to
the factory with value 0, under a label line naming the call and the token. The Safe's threshold of signers signs it,
and one executes it. For a local stack, `anvil --fork-url $MAINNET_RPC_URL` and run the same scripts against
`http://127.0.0.1:8545`; the fork keeps chain id 1, and `.gitignore` keeps those rehearsal records out of git. An ignore
rule does not cover a file git already tracks, so check `git status` after a rehearsal.

## Operations runbook

No bot holds a role in Xindex, so these duties have owners and deadlines. Watch the events that start each clock.

| Duty | Starts with | Deadline | Who | How |
|---|---|---|---|---|
| Veto a wrong listing | `ListingProposed` | before `eta` (2 days) | guardian or owner | check the token's address against the coin and the decimals recorded against the token's; `cancelListing(token)` on the factory |
| Execute a listing | its `eta` | `eta + PROPOSAL_WINDOW`, or it expires silently | anyone, owner signers first | `V5_MODE=execute` at the eta; `listingPending(token)` says whether it can still run |
| Keep an honest executor bidding | before the first rebalance | none: without one, a lone executor keeps up to the quote's tolerance of what it trades, out of the holders' value | the keeper's operator first, and anyone else who runs an executor | the keeper prices its own trades off chain from Pyth's prices on Hermes, which requires an API key (`PYTH_API_KEY`); no contract waits on it. With no bidder, a lone executor fills at the auction's last second and keeps up to the tolerance of what it trades, counted at the quote's prices, and the market's move since the start on top (CA-M5); under a quote that refuses nothing, the index's distance from its weights: 0.3 to 0.6% of an index in an ordinary week, about 5% in one fill after one coin of two doubles |
| Start every rebalance, with a quote | `canStartRebalance()`: `earliestRebalance()` passed, which is the index's own interval after its creation for its first rebalance, and `MIN_REBALANCE_INTERVAL`, a week, after each fill | none, but an index nobody starts does not rebalance and drifts from its weights; no funds are at risk | owner or guardian, and nobody else | `startRebalance(keepMask, prices, tolerance)` through the Safe, one transaction per index: one price per component per raw unit, in one unit of account, an Ondo token at its share's price times its sValue and a Coinbase stock token at its share's price times its `multiplier()`, and a tolerance under 1e18 wide enough for the market's move over the proposal's six hours, or nothing fills and it expires. A fill must then bring in, at those prices, at least `1 − tolerance` of what it takes out, so an executor alone keeps at most the tolerance of what it trades, counted at the quote's prices, which are fixed at the start: after the market moves, a fill can cost the index the tolerance and that move on top (CA-M5). A quote only refuses: a wrong one stops its own proposal, as a cancel does. An index near its weights offers a fill nothing, and its auction expires unfilled |
| Replace a proposal | a quote gone stale, or a keep needed after the start | before a lone fill at the auction's end: the 2 hours of notice and the 4 of auction | guardian or owner | one Safe transaction: `cancelRebalance(proposalId)`, naming the proposal the signers read (`RebalanceStarted`'s id, `proposalCount()`), then `startRebalance(keepMask, prices, tolerance)`. If the other role has replaced that proposal by the time the transaction lands, the cancel reverts `StaleProposal` and the batch with it, where a plain `cancelRebalance()` would cancel the newer, reviewed proposal and post an older quote over it (CA-S02) |
| Check each rebalance | `RebalanceStarted` | before the fill | guardian | watch the components: a coin its issuer mints without limit, a bridge in doubt, a corporate action; `cancelRebalance(proposalId)` on the index, then a start with a keep mask and a quote |
| Watch the other role's starts | `RebalanceStarted` with a non-zero `keepMask`, and `RebalanceQuoted` with prices far from the market | before `eta` (2 hours) | owner signers | while a guardian replacement is pending, cancel the outgoing guardian's proposals (RT-07) |
| Fill auctions | the auction opens at `eta` | `eta + AUCTION_DURATION` | any executor contract | anyone may run the keeper in `keeper/`, which holds no role; executors competing to fill earlier are what make the price fair, and a lone one keeps the index's distance from its weights |
| Fill requests | a `MintRequested` or `RedeemRequested` event | the request's `deadline` | anyone who holds or can issue the shares, or the stablecoin | the keeper in `keeper/` fills at the request's limit when that pays; the surplus over the limit is the filler's |
| Restock the wrapped and real-world legs | the keeper's `restock <coins>` log | before the auction that needs them | the restock service for AVAX, the listed copy it serves on Ethereum, and, with a Uniswap API key, for the nine Ondo stocks the keeper values everywhere, through UniswapX; the keeper's operator for the rest | the service buys each on its home chain and bridges it into the executor through Wormhole's Token Bridge (`keeper/restock.mjs`); for a copy from a chain it does not serve and for Tether Gold, bridge through Wormhole's Portal or acquire the token, and send it to the executor; for an Ondo stock or ETF, mint it through Ondo's desk or buy it, and send it to the executor |
| Keep the restock service running | its `gas below its minimum` or `still pending` log | before the next restock | the treasury's operator | send gas to the treasury's wallet on that chain, or cancel the transaction stuck past a fee spike (`keeper/README.md`, Restock) |
| Renew a restock allowance | its `restock allowance ... is spent` log | before that coin's stock runs out | the executor's owner | `setRestockAllowance(<copy>, <amount>)`, or the other allowance the log names; what arrives through the bridge earns the keeper stock allowance only within it (RS-1) |
| Rebalance around a frozen component | a paused or blacklisting component | each auction | guardian | the guardian's Safe calls `cancelRebalance(proposalId)`, then `startRebalance(keepMask, prices, tolerance)`, on the index; an executor fills it like any other auction, naming the kept component's units unchanged |
| Restart after an unfilled auction | `eta + AUCTION_DURATION` passed with no `Rebalanced` | none, but the index drifts until one of them restarts | owner or guardian | `canStartRebalance()`, then `startRebalance(keepMask, prices, tolerance)` with a new quote, in the same second if they wish; nothing holds them off after an expiry or a cancel |
| Re-check venue depth per leg | monthly, and before a large mint or burn | none | app | V3 and V4 depth move independently; the route is the app's choice |
| Watch guardian changes | `GuardianProposed` | `eta` (7 days) | owner signers, guardian, app | a security alert: once executed, the new guardian's veto replaces the old one. `guardianChangePending()` says whether it is still executable |
| Approve a creating wallet | the listings executed, or a new wallet of the team's | none, but nobody creates an index before | owner signers | `setApprovedCreator(wallet, true)` through the Safe, at once; `isApprovedCreator(wallet)` confirms it, and `CreatorApprovalSet` records it. Withdrawing an approval reaches no index that exists |
| Hand over factory ownership | `OwnershipTransferStarted` | none: it takes effect as soon as the new owner accepts | owner signers, then the new owner | the one admin change with no delay and no veto; announce it first, and the new owner has to meet the rules the deploy script checks |

## Testnet (Sepolia)

**What runs on Sepolia is the oracle-free build of `5b7635f`**, not this branch's build, where every start is the
owner's or guardian's and quoted, which is not deployed there. The table below is the record of what is deployed.
That build judges a fill on units alone unless its start posted a quote, and anyone may start a rebalance there
without one. It has no `createAndIssue`, no change of weights, no mint pause, no `cancelRebalance(proposalId)` and no
partial `claim`; an index there is created with `createIndex` and issued
afterwards. Its zap and basket builder take legs without a `localRoute`, so this branch's `abi/` does not encode their
calls: an app reads that deployment through the ABIs of `5b7635f` (`git show 5b7635f:abi/IndexZap.json`). Its
`MintRequests` returns the same `Request` as this build's, but has neither the bound `requestMint` and
`requestRedeem` overloads nor `totalEscrow`. Its factory deployed its `WeightedMath` and hub implementation itself,
and `checkDeployment` passes on the deployment.

The deployment's owner is a 2-of-3 test Safe and its guardian an externally owned account (a mainnet owner needs at
least 3 signatures, and a mainnet guardian is a Safe of at least two). The four listings (tWBTC, WETH, tLINK, tUNI)
are proposed through the Safe; the factory's `isWhitelisted(token)` and `listingPending(token)` say whether each has
executed. The owner Safe's three signers are the factory's approved creators.

The previous deployment, the Pyth-priced build of v5 from `07aeae1`, stays on chain under the same owner and on the
same test market; nothing in this repository drives it. Its factory lists with `proposeListing(token, priceId)`, its
`executeRebalance(data, priceUpdate)` is payable and reads a signed Pyth update, and its auctions run 24 hours. Its
zap was redeployed alone from `70ffa6f` with ether and permit entry points that the current builds do not have. v3
also runs there, deployed from `4b4dbe4` (tag `v3.0.0`).

Sepolia runs Glamsterdam (EIP-8037): creating contracts and storage costs two to four times what
Foundry's local simulation charges, so `forge script` broadcasts need `--gas-estimate-multiplier 900` (the factory
alone took 63.6M gas), while `cast send` takes the node's own estimate.

`script/testnet/SetupTestMarket.s.sol` deploys stand-ins for USDC, WBTC, LINK and UNI as `FaucetToken`s, where any
account can `drip()` a small amount once a day, each with a Uniswap V3 WETH pool at a mainnet-like price so the zap has
a V3 route to swap through. Nothing in Xindex reads those pools' prices. `create` logs the `V5_WHITELIST` value for
`ConfigureWeighted`: the addresses of tWBTC, WETH, tLINK and tUNI. Faucet tokens have no value and their supply grows
with every drip, which nothing reads.

**No V4 pools on this market.** The V4 legs are proven on mainnet forks and against a strict mock of the Universal
Router's encoding, not on Sepolia.

| Sepolia contract | Address |
|---|---|
| WETH | `0xfFf9976782d46CC05630D1f6eBAb18b2324d6B14` |
| Uniswap Universal Router | `0x3A9D48AB9751398BbFa63ad67599Bb04e4BdF98b` |
| Uniswap V4 PoolManager | `0xE03A1074c86CFeDd5C142C4F04F1a1536e203543` |
| Uniswap QuoterV2 | `0xEd1f6473345F45b75F8179591dd5bA1888cf2FB3` |
| Uniswap SwapRouter02 | `0x3bFA4769FB09eefC5a80d6E87c3B9C650f7Ae48E` |
| Uniswap V3 factory | `0x0227628f3F023bb0B980b67D528571c95c6DaC1c` |
| Uniswap NonfungiblePositionManager | `0x1238536071E1c677A632429e3655c799b22cDA52` |
| WeightedIndexFactory (`5b7635f`, blocks 12,163,487 to 12,163,495 with the next four) | `0x60b3CAA43781DE2385E3DFDb05FBfA0B9880549C` |
| WeightedHub implementation | `0x00DAadC7e118298563d85405422827c65A7A3308` |
| IndexZap | `0xc915E58293f128F11Cb61A9a186aeC6f3AC390EA` |
| BasketBuilder | `0xcf422f4C9acCeF6284C416Fbe31926db909BA398` |
| MintRequests | `0x3A295af2E384FA7cdeF76651963357Bf050e994D` |
| Owner (2-of-3 Safe) | `0x2Fb4b72C689E21D0d33Bd9D66DbEAdC60b6b0CA2` |
| Guardian | `0x8cef9aAa300aA0A1EA5A0D8593EFc9ADED7B55a1` |
| Pyth (the keeper's prices; read by the previous deployment's hub, and by no contract of `5b7635f` or of this build) | `0xDd24F84d36BF92C65F92307595335bdFab5Bbd21` |
| Wormhole Token Bridge | `0xDB5492265f6038831E89f495670FF909aDe94bd9` |
| tUSDC (FaucetToken, 6 decimals) | `0xD1aF4223B129071f7a1a27ED367E4D72cd7cF8D3` |
| tUSDT (FaucetToken, 6 decimals; no Uniswap pool yet, so only limit orders use it) | `0x33780f7352fA32D4736449516066DF56C7DcF1c1` |
| tWBTC / tLINK / tUNI (FaucetToken) | `0x656C9999ad6092F813996C30a2dbe89Ff2F670A9` / `0xC02F993785FC45cF48bF61c24DCbB11F9085A4E4` / `0xc34fE6c23897ae506368cF3acb0Db96d6D63Bf85` |

The previous deployment, the Pyth-priced build of `07aeae1`:

| Previous Sepolia contract | Address |
|---|---|
| WeightedIndexFactory (blocks 11,998,381 to 11,998,385 with the next four) | `0x787139b915753F0CfFfa14708D1e665dCf5AA0bA` |
| WeightedHub implementation | `0x3ae717ffeE17D3FAd861447703F31011eB8DC609` |
| WeightedMath | `0xd22BDeF312560309686483F4983966d810f3FA85` |
| IndexZap (redeployed alone from `70ffa6f`, block 12,055,700, with the ether and permit-mint entry points; the first zap, `0x1CC5cC8bE9553cFe952a4A330071C20cE96d9924`, has neither) | `0xa0CD6C2DB622d28F350423119cAab2C331b759ff` |
| BasketBuilder | `0xa4AB1233D1Eb2ddcA77C27579A8cB41156452E13` |
| MintRequests | `0x5b092e8A8ab29A12e2D91bE96C307759B2a12b81` |

### A new deployment

A new factory is a whole new deployment: the factory takes the `WeightedMath` deployed just before it and deploys the
hub's implementation, and the zap, the basket builder and `MintRequests` are each built for one factory. Deploying this
build therefore means every step below except, if the test market above is reused, the first. The listings are token
addresses, and the owner approves the creating wallets after them. Every rebalance there is started by the owner's Safe
or the guardian with a quote, as on a mainnet. Indexes of the deployed build stay where they are and are not moved. The
keeper's executor is built for one factory and one `MintRequests` too, so it is deployed again, and the app and its
backend are pointed at the new addresses. Until then the Sepolia deployment and this repository's `abi/` are two builds.
A deployer that is an EIP-7702 delegated account has its gapped nonces refused by Sepolia's nodes: broadcast with
`--slow`, and `--resume` after a partial broadcast.

```bash
export SEPOLIA_RPC_URL=https://ethereum-sepolia-rpc.publicnode.com
DEPLOYER=$(cast wallet address --account sepolia-deployer)

# 1. tokens and priced pools, then liquidity in a later block: 0.3 WETH in the tUSDC pool, 0.1 in each other
MARKET_MODE=create forge script script/testnet/SetupTestMarket.s.sol --rpc-url sepolia --account sepolia-deployer --sender $DEPLOYER --broadcast
MARKET_MODE=seed MARKET_TOKENS=<logged by create> forge script script/testnet/SetupTestMarket.s.sol --rpc-url sepolia --account sepolia-deployer --sender $DEPLOYER --broadcast

# 2. WeightedMath, the factory (which deploys the WeightedHub implementation), the zap, the basket builder and
#    MintRequests; USDT is any second 6-decimal test token, a FaucetToken for instance (tUSDT above)
OWNER=<Safe> GUARDIAN=<guardian> UNIVERSAL_ROUTER=0x3A9D48AB9751398BbFa63ad67599Bb04e4BdF98b \
  USDC=<tUSDC logged by create> USDT=<a second test stablecoin> \
  forge script script/DeployWeighted.s.sol --rpc-url sepolia --account sepolia-deployer --sender $DEPLOYER --broadcast \
  --gas-estimate-multiplier 900

# 3. print the listing proposals and sign them as one batch in the Safe app
V5_MODE=safe V5_FACTORY=<factory> V5_WHITELIST=<logged by create> V5_LIST=all \
  V5_USDC=<tUSDC logged by create> V5_USDT=<the second test stablecoin> \
  forge script script/ConfigureWeighted.s.sol --rpc-url sepolia

# 4. 2 to 9 days later, from any account
V5_MODE=execute V5_FACTORY=<factory> V5_WHITELIST=<same> forge script script/ConfigureWeighted.s.sol --rpc-url sepolia --account sepolia-deployer --sender $DEPLOYER --broadcast --gas-estimate-multiplier 900

# 5. the owner approves each wallet that creates indexes, signed in the Safe app; nobody can create one before
cast calldata "setApprovedCreator(address,bool)" <wallet> true
cast call <factory> "isApprovedCreator(address)(bool)" <wallet> --rpc-url $SEPOLIA_RPC_URL
```

Add `--verify` with `ETHERSCAN_API_KEY` set to verify the contracts, so testers can call `drip()` from Etherscan.
`USD_POOL_WETH` and `TOKEN_POOL_WETH` (in wei) change the liquidity `seed` adds. Timing is mainnet's: listings take 2
days, and a rebalance can start an index's interval, at least 7 days, after its creation, followed by 2 hours of notice
and a 4-hour auction, as on mainnet, opened only by the owner or the guardian with a quote; a fill names its units and
is held to that quote. The test pools are shallow and nobody arbitrages them, so zap prices on this market say nothing
about mainnet. `test/fork/WeightedExecutorV3.sol` fills auctions through SwapRouter02; it is a test fixture without
slippage limits, so never fund it on mainnet.

### The keeper on Sepolia

The keeper of this branch serves no index of Sepolia's current deployment: it checks at startup that the hub's storage
is laid out as this build's (`HUB_SLOTS`), and the hub of `5b7635f` keeps `restartAllowedAt` where this build keeps its
quote. No keeper executor is deployed for that factory. Once this build is deployed there, the keeper (`keeper/`) runs
on Sepolia with `CHAIN_ID=11155111`, which takes the market of the table above, with an executor deployed for the new
factory and `MintRequests` as below. `FILL_AUCTIONS=0` serves requests only; no auction fill has been tried on Sepolia.
A request fill values the basket at the keeper's own prices, off chain: Hermes' prices, each kept only where Sepolia's
Pyth contract confirms the signed update that carries it, so the keeper needs `PYTH_API_KEY`. The stand-ins are priced
at the real coins' feeds, and the backend's market maker keeps the test pools at those prices. A request fill valued
through Sepolia's Pyth has not been tried yet.

```bash
cd keeper
# the executor: SwapRouter02, tUSDC, the factory, MintRequests, the Token Bridge, its owner, the keeper's address
forge create src/KeeperExecutor.sol:KeeperExecutor --rpc-url $SEPOLIA_RPC_URL --account sepolia-deployer --broadcast \
  --gas-limit 16000000 --constructor-args 0x3bFA4769FB09eefC5a80d6E87c3B9C650f7Ae48E \
  0xD1aF4223B129071f7a1a27ED367E4D72cd7cF8D3 <factory> \
  <MintRequests> 0xDB5492265f6038831E89f495670FF909aDe94bd9 <owner> <keeper> \
  0x0000000000000000000000000000000000000000 0
# no DEX beside Uniswap on Sepolia: the local router is zero, of kind None (on BNB Chain PancakeSwap's SmartRouter
# 0x13f4EA83D0bd40E75C8222255bc855a974568Dd4 with 1, on Base Aero's SwapRouter 0x9Ee35Bf1bd69a03c6F0393582030fCe8Bb93D418
# with 2, as keeper/bot/config.mjs names them)
# the owner lets request fills spend the float, and the float is tUSDC from the faucet
cast send <executor> "setRequestUsdcAllowance(uint256)" 1000000000 --rpc-url $SEPOLIA_RPC_URL --account <owner>
cast send 0xD1aF4223B129071f7a1a27ED367E4D72cd7cF8D3 "transfer(address,uint256)" <executor> <amount> --rpc-url $SEPOLIA_RPC_URL --account <holder>
npm install
CHAIN_ID=11155111 FILL_AUCTIONS=0 RPC_URL=$SEPOLIA_RPC_URL KEEPER_KEY=... FACTORY=<factory> \
  EXECUTOR=<executor> PYTH_API_KEY=... npm start
```
