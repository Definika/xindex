// viem's chain of each chain id the keeper runs on (bot/config.mjs `CHAINS`), one map for the bot and the invariant
// checker, so a chain added to one is a chain both can talk to.

import { base, baseSepolia, bsc, mainnet, sepolia } from "viem/chains";

/// viem's definition of each chain the keeper runs on: its multicall refuses a block before the chain's own Multicall3
/// was deployed, and mainnet's dates from block 14,353,601, past Sepolia's head. Without one, viem has no Multicall3
/// to call at all.
export const VIEM_CHAINS = Object.freeze({ 1: mainnet, 56: bsc, 8453: base, 84532: baseSepolia, 11155111: sepolia });
