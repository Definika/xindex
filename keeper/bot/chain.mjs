// The keeper's view of its chain (Ethereum, BNB Chain or Base), through viem: pinned reads, calls with state and block
// overrides, revert names, and signed sends. ABIs come from the repo's committed `abi/` and from the executor's own build (`keeper/out`).

import { readFileSync } from "node:fs";
import {
  createPublicClient,
  decodeErrorResult,
  decodeFunctionResult,
  encodeFunctionData,
  http,
  keccak256,
  numberToHex,
  pad,
  parseAbi,
  recoverAddress,
  serializeTransaction,
} from "viem";
import { privateKeyToAccount, publicKeyToAddress } from "viem/accounts";
import { HUB_SLOTS } from "./config.mjs";
import { createKeyVault } from "./key-vault.mjs";
import { VIEM_CHAINS } from "./viem-chains.mjs";
import { barAt, BAR_HALF_LIFE } from "./units.mjs";

const load = (path) => JSON.parse(readFileSync(new URL(path, import.meta.url), "utf8"));

function executorAbi() {
  try {
    return load("../out/KeeperExecutor.sol/KeeperExecutor.json").abi;
  } catch {
    throw new Error("keeper/out has no KeeperExecutor build: run `forge build --root keeper` first");
  }
}

export const ABI = {
  hub: load("../../abi/WeightedHub.json"),
  factory: load("../../abi/WeightedIndexFactory.json"),
  requests: load("../../abi/MintRequests.json"),
  executor: executorAbi(),
  erc20: parseAbi([
    "function balanceOf(address) view returns (uint256)",
    "function symbol() view returns (string)",
    "function decimals() view returns (uint8)",
  ]),
  multicall3: parseAbi([
    "function getCurrentBlockTimestamp() view returns (uint256)",
    "struct Call3Value { address target; bool allowFailure; uint256 value; bytes callData; }",
    "struct Result { bool success; bytes returnData; }",
    "function aggregate3Value(Call3Value[] calls) payable returns (Result[] returnData)",
  ]),
  quoter: parseAbi([
    "function quoteExactInput(bytes path, uint256 amountIn) returns (uint256 amountOut, uint160[], uint32[], uint256)",
    "function quoteExactOutput(bytes path, uint256 amountOut) returns (uint256 amountIn, uint160[], uint32[], uint256)",
  ]),
  v3Factory: parseAbi(["function getPool(address, address, uint24) view returns (address)"]),
  // Aero's concentrated-liquidity factory, pool and Metaquoter on Base: pools keyed by tick spacing, a slot0 one field
  // shorter than Uniswap's, and quotes along a list of pools from the token paid (bot/routes.mjs).
  aeroFactory: parseAbi(["function getPool(address, address, int24) view returns (address)"]),
  aeroPool: parseAbi([
    "function slot0() view returns (uint160 sqrtPriceX96, int24 tick, uint16 observationIndex, uint16 observationCardinality, uint16 observationCardinalityNext, bool unlocked)",
  ]),
  metaquoter: parseAbi([
    "function quoteExactInput(address[] pools, address tokenIn, uint256 amountIn) returns (uint256 amountOut, uint160[], uint32[])",
    "function quoteExactOutput(address[] pools, address tokenIn, uint256 amountOut) returns (uint256 amountIn, uint160[], uint32[])",
  ]),
  // OP Stack's GasPriceOracle predeploy: what posting a transaction of `size` bytes to Ethereum may cost, at most.
  l1FeeOracle: parseAbi(["function getL1FeeUpperBound(uint256 size) view returns (uint256)"]),
  v3Pool: parseAbi([
    "function slot0() view returns (uint160 sqrtPriceX96, int24 tick, uint16 observationIndex, uint16 observationCardinality, uint16 observationCardinalityNext, uint8 feeProtocol, bool unlocked)",
  ]),
  // Pyth's contract, which the keeper asks to confirm a price Hermes served. No protocol contract reads it.
  pyth: parseAbi([
    "function getUpdateFee(bytes[] updateData) view returns (uint256)",
    "struct Price { int64 price; uint64 conf; int32 expo; uint256 publishTime; }",
    "struct PriceFeed { bytes32 id; Price price; Price emaPrice; }",
    "function parsePriceFeedUpdates(bytes[] updateData, bytes32[] priceIds, uint64 minPublishTime, uint64 maxPublishTime) payable returns (PriceFeed[] priceFeeds)",
    "error InsufficientFee()",
    "error InvalidUpdateData()",
    "error InvalidUpdateDataSource()",
    "error InvalidWormholeVaa()",
    "error PriceFeedNotFoundWithinRange()",
    "error PriceFeedNotFound()",
  ]),
};
const ERRORS = [...ABI.hub, ...ABI.factory, ...ABI.requests, ...ABI.executor, ...ABI.pyth].filter((x) => x.type === "error");

/// Multicall3, at one address on every chain the keeper runs on: its clock tells whether the RPC honours overrides.
const MULTICALL3 = "0xcA11bde05977b3631167028862bE2a173976CA11";

/// The revert data inside a viem error, if any.
function revertData(error) {
  for (let e = error; e; e = e.cause) {
    for (const d of [e.data, e.data?.data, e.raw]) if (typeof d === "string" && /^0x[0-9a-fA-F]*$/.test(d)) return d;
  }
  return null;
}

/// Whether a call failed because the contract reverted, as opposed to the RPC failing (a timeout, a rate limit): only
/// a revert says something about the chain.
export function isRevert(error) {
  if (revertData(error) !== null) return true;
  for (let e = error; e; e = e.cause) if (/revert/i.test(String(e.shortMessage ?? e.details ?? e.message ?? ""))) return true;
  return false;
}

/// A readable name for why a call reverted: the decoded custom error, the raw selector, or the node's message.
export function revertReason(error) {
  const data = revertData(error);
  if (data && data.length >= 10) {
    try {
      const d = decodeErrorResult({ abi: ERRORS, data });
      return d.args?.length ? `${d.errorName}(${d.args.map(String).join(", ")})` : d.errorName;
    } catch {
      return `revert ${data.slice(0, 10)}`;
    }
  }
  return String(error?.shortMessage ?? error?.details ?? error?.message ?? error).split("\n")[0];
}

const hex = (x) => numberToHex(x);
const word = (x) => pad(numberToHex(x), { size: 32 });

/// The keeper's account: its private key's, or one whose every signature the vault's HSM makes (bot/key-vault.mjs).
/// The vault returns r and s alone, so the parity is the one that recovers the key's own address.
export async function keeperAccount(cfg, vault = cfg.keyVault ? createKeyVault(cfg.keyVault) : null) {
  if (!vault) return privateKeyToAccount(cfg.keeperKey);
  const address = publicKeyToAddress(await vault.publicKey());
  return {
    address,
    async signTransaction(tx) {
      const hash = keccak256(serializeTransaction(tx));
      const { r, s } = await vault.sign(hash);
      for (const yParity of [0, 1]) {
        const signature = { r, s, yParity };
        if ((await recoverAddress({ hash, signature })) === address) return serializeTransaction(tx, signature);
      }
      throw new Error("the vault's signature recovers to neither parity's address: it is not this key's");
    },
  };
}

export function createChain(cfg, account) {
  const client = createPublicClient({
    chain: VIEM_CHAINS[cfg.chain.chainId],
    transport: http(cfg.rpcUrl, { timeout: cfg.rpcTimeoutMs ?? 15_000, retryCount: 2 }),
  });

  const read = (address, abi, functionName, args, blockNumber) =>
    client.readContract({ address, abi, functionName, args, blockNumber });

  const multicall = (contracts, blockNumber) => client.multicall({ contracts, blockNumber, allowFailure: true });

  /// A call at `blockNumber` with optional overrides: `state` maps an address to `{slot: value}` (stateDiff), and
  /// `block` = {number, time} runs it as if in that block. Returns the decoded outputs of `functionName`.
  async function call({ to, abi, functionName, args, value = 0n, from = account.address, gas }, blockNumber, over = {}) {
    const data = encodeFunctionData({ abi, functionName, args });
    // With `gas`, the call runs with exactly the limit a transaction would send, so a fill that only fits the node's
    // default limit is seen to fail (RX-21, RX-36).
    const tx = { from, to, data, value: hex(value) };
    if (gas !== undefined) tx.gas = hex(gas);
    const state = {};
    for (const [address, slots] of Object.entries(over.state ?? {})) {
      state[address] = { stateDiff: Object.fromEntries(Object.entries(slots).map(([s, v]) => [word(BigInt(s)), word(v)])) };
    }
    const block = over.block ? { number: hex(over.block.number), time: hex(over.block.time) } : {};
    const result = await client.request({
      method: "eth_call",
      params: [tx, hex(blockNumber), state, block],
    });
    return decodeFunctionResult({ abi, functionName, data: result });
  }

  /// Runs `calls`, each `{to, abi, functionName, args, value}`, one after the other inside one eth_call, through
  /// Multicall3's `aggregate3Value`, at `blockNumber` with `over`. Returns one entry per call: `{ok: true, result}`
  /// with its decoded outputs, or `{ok: false, error}` with an error that carries the call's revert data, which
  /// {revertReason} names. It is how the keeper asks an index something that depends on prices nobody has posted yet:
  /// Pyth's update first, then the question, in the order the fill itself runs them. The calls' sender is Multicall3,
  /// which neither Pyth nor a view cares about.
  async function callAfter(calls, blockNumber, over = {}) {
    const batch = calls.map((c) => ({
      target: c.to,
      allowFailure: true,
      value: c.value ?? 0n,
      callData: encodeFunctionData({ abi: c.abi, functionName: c.functionName, args: c.args }),
    }));
    const value = batch.reduce((sum, c) => sum + c.value, 0n);
    const results = await call({ to: MULTICALL3, abi: ABI.multicall3, functionName: "aggregate3Value", args: [batch], value }, blockNumber, over);
    return results.map((r, i) => {
      if (!r.success) return { ok: false, error: Object.assign(new Error("the call reverted"), { data: r.returnData }) };
      // A call that returns nothing, as Pyth's update does, has nothing to decode.
      if (r.returnData === "0x") return { ok: true, result: undefined };
      return { ok: true, result: decodeFunctionResult({ abi: calls[i].abi, functionName: calls[i].functionName, data: r.returnData }) };
    });
  }

  /// Signs and broadcasts `tx` (see TxTracker), returning its hash. A node that already holds it reports the hash.
  async function send(tx) {
    const serialized = await account.signTransaction({
      chainId: cfg.chain.chainId,
      type: "eip1559",
      nonce: Number(tx.nonce),
      to: tx.to,
      data: tx.data,
      value: tx.value,
      gas: tx.gas,
      maxFeePerGas: tx.maxFeePerGas,
      maxPriorityFeePerGas: tx.maxPriorityFeePerGas,
    });
    const hash = keccak256(serialized);
    try {
      await client.request({ method: "eth_sendRawTransaction", params: [serialized] });
    } catch (error) {
      const message = String(error?.details ?? error?.message ?? error);
      throw Object.assign(new Error(message), { hash });
    }
    return hash;
  }

  const txIo = {
    address: account.address,
    latestNonce: async () => BigInt(await client.getTransactionCount({ address: account.address, blockTag: "latest" })),
    pendingNonce: async () => BigInt(await client.getTransactionCount({ address: account.address, blockTag: "pending" })),
    /// The receipt of `hash`, or null when the node holds none. Any other failure throws: a timeout or a node behind
    /// says nothing about the transaction, and read as "no receipt" it scored a mined fill as replaced, its outcome
    /// dropped (RZ-6).
    receipt: async (hash) => {
      try {
        return await client.getTransactionReceipt({ hash });
      } catch (error) {
        if (error?.name === "TransactionReceiptNotFoundError") return null;
        throw error;
      }
    },
    send,
  };

  /// What the chain charges on top of gas for posting a transaction of `data` to Ethereum, at most, in the gas coin's
  /// wei: Base's L1 data fee, read from its GasPriceOracle at `blockNumber`; zero on a chain that charges none. The
  /// bound is the oracle's own for the transaction's size, the calldata plus what a signed EIP-1559 envelope adds, so
  /// a fill is never counted cheaper than it is.
  async function l1Fee(data, blockNumber) {
    if (!cfg.chain.l1FeeOracle) return 0n;
    const size = BigInt((data.length - 2) / 2 + 200);
    return read(cfg.chain.l1FeeOracle, ABI.l1FeeOracle, "getL1FeeUpperBound", [size], blockNumber);
  }

  /// Refuses to run against anything but the deployment and RPC this keeper is built for.
  async function checkSetup() {
    const chainId = await client.getChainId();
    if (chainId !== cfg.chain.chainId) throw new Error(`chain ${chainId} is not ${cfg.chain.name}`);
    const at = await client.getBlockNumber();
    const ex = (fn) => read(cfg.executor, ABI.executor, fn, [], at);
    const [keeper, router, usdc, factory, requests, localRouter, localKind] = await Promise.all([
      ex("keeper"),
      ex("ROUTER"),
      ex("USDC"),
      ex("FACTORY"),
      ex("REQUESTS"),
      ex("LOCAL_ROUTER"),
      ex("LOCAL_KIND"),
    ]);
    const same = (a, b) => a.toLowerCase() === b.toLowerCase();
    if (!same(keeper, account.address)) throw new Error(`the executor's keeper is ${keeper}, not this bot's ${account.address}`);
    if (!same(router, cfg.chain.swapRouter02)) throw new Error(`the executor routes through ${router}, not SwapRouter02`);
    // The chain's own DEX the bot routes legs through is the one the executor reaches, of the same kind, or neither has one.
    const dex = cfg.chain.localDex;
    const wanted = dex ? { router: dex.router, kind: dex.kind } : { router: "0x0000000000000000000000000000000000000000", kind: 0 };
    if (!same(localRouter, wanted.router) || Number(localKind) !== wanted.kind) {
      throw new Error(`the executor's own DEX is ${localRouter} of kind ${localKind}, not ${wanted.router} of kind ${wanted.kind}`);
    }
    if (!same(usdc, cfg.chain.usdc)) throw new Error(`the executor's float is ${usdc}, not ${cfg.chain.name}'s USDC`);
    if (!same(factory, cfg.factory)) throw new Error(`the executor fills ${factory}'s indexes, not FACTORY's`);
    const requestsFactory = await read(requests, ABI.requests, "FACTORY", [], at);
    if (!same(requestsFactory, factory)) throw new Error(`the executor's request escrow ${requests} is on another factory`);
    // Every dollar the bot counts in the float is the float's raw units over its decimals, which the chain table
    // states: a token that says otherwise is not the float the bot was set up for. The request escrow's two
    // stablecoins are read with theirs, which value its requests (BNB Chain's both have eighteen).
    const floatDecimals = Number(await read(usdc, ABI.erc20, "decimals", [], at));
    if (floatDecimals !== cfg.chain.usdcDecimals) {
      throw new Error(`the float has ${floatDecimals} decimals, not the ${cfg.chain.usdcDecimals} ${cfg.chain.name}'s USDC has`);
    }
    const stables = await Promise.all(["USDC", "USDT"].map((fn) => read(requests, ABI.requests, fn, [], at)));
    const stableDecimals = new Map();
    for (const stable of stables) stableDecimals.set(stable.toLowerCase(), Number(await read(stable, ABI.erc20, "decimals", [], at)));

    const implementation = await read(cfg.factory, ABI.factory, "IMPLEMENTATION", [], at);
    const duration = await read(implementation, ABI.hub, "AUCTION_DURATION", [], at);
    const delay = await read(implementation, ABI.hub, "REBALANCE_DELAY", [], at);
    const block = await client.getBlock({ blockNumber: at });
    const time = block.timestamp + 1000n;
    const clock = await call({ to: MULTICALL3, abi: ABI.multicall3, functionName: "getCurrentBlockTimestamp", args: [] }, at, {
      block: { number: at + 1n, time },
    });
    if (clock !== time) throw new Error("the RPC ignores eth_call block overrides: the keeper needs them");
    const layout = { state: { [implementation]: { [HUB_SLOTS.eta]: 1234n, [HUB_SLOTS.keepMask]: 5n, [HUB_SLOTS.quoteTolerance]: 7n } } };
    const [eta, keepMask] = await call({ to: implementation, abi: ABI.hub, functionName: "pendingRebalance", args: [] }, at, layout);
    const [, tolerance] = await call({ to: implementation, abi: ABI.hub, functionName: "rebalanceQuote", args: [] }, at, layout);
    if (eta !== 1234n || keepMask !== 5n || tolerance !== 7n) throw new Error("WeightedHub's storage layout is not the one the keeper knows");
    // The bar one half-life into an auction, read from the hub with both overrides, is the one the bot computes: a hub
    // of another build, which the bot's units would not clear, is refused before anything is sent.
    if (cfg.fillAuctions) {
      let bar;
      try {
        bar = await call({ to: implementation, abi: ABI.hub, functionName: "currentBar", args: [] }, at, {
          block: { number: at + 1n, time },
          state: { [implementation]: { [HUB_SLOTS.eta]: time - BAR_HALF_LIFE } },
        });
      } catch (error) {
        throw new Error(`this factory's hub has no bar to read (${revertReason(error)}): it is not the oracle-free build; serve it with FILL_AUCTIONS=0`);
      }
      if (bar !== barAt(BAR_HALF_LIFE)) throw new Error("WeightedHub's bar is not the one the keeper computes");
    }
    return { implementation, pyth: cfg.chain.pyth, duration, delay, requests, stableDecimals };
  }

  return {
    client,
    account,
    read,
    multicall,
    call,
    callAfter,
    txIo,
    checkSetup,
    isRevert,
    blockNumber: () => client.getBlockNumber({ cacheTime: 0 }),
    block: (blockNumber) => client.getBlock({ blockNumber }),
    l1Fee,
  };
}
