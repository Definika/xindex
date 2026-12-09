import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { BASE_PRICE_IDS, BNB_PRICE_IDS, MAINNET_PRICE_IDS } from "../../bot/price-ids.mjs";
import { SHARE_PRICED_IDS } from "../../bot/config.mjs";

const read = (path) => readFileSync(new URL(`../../../script/${path}`, import.meta.url), "utf8");

test("the keeper's price ids are the list's coins, each at its address and PythIds.sol's id of the same name", () => {
  const listed = [...read("Listings.sol").matchAll(/tokens\[\d+\] = M\.(\w+);/g)].map((m) => m[1]);
  const addressOf = new Map([...read("MainnetAddresses.sol").matchAll(/address internal constant (\w+) = (0x[0-9a-fA-F]{40});/g)].map((m) => [m[1], m[2]]));
  const idOf = new Map([...read("PythIds.sol").matchAll(/bytes32 internal constant (\w+) = (0x[0-9a-f]{64});/g)].map((m) => [m[1], m[2]]));
  assert.equal(listed.length, 414);
  assert.equal(Object.keys(MAINNET_PRICE_IDS).length, 414);
  for (const name of listed) {
    assert.ok(addressOf.has(name) && idOf.has(name), `${name} has an address and an id`);
    assert.equal(MAINNET_PRICE_IDS[addressOf.get(name).toLowerCase()], idOf.get(name), name);
  }
  assert.equal(new Set(Object.values(MAINNET_PRICE_IDS)).size, 414, "no two coins share a feed");
});

/// The tokens of `book`'s `all()` it names one by one, in order, and every address constant of the book.
function listOf(book) {
  const source = read(book);
  const all = source.slice(source.indexOf("function all()"));
  const names = [...all.slice(0, all.indexOf("\n    }\n")).matchAll(/tokens\[\d+\] = (\w+);/g)].map((m) => m[1]);
  const addressOf = new Map([...source.matchAll(/address internal constant (\w+) = (0x[0-9a-fA-F]{40});/g)].map((m) => [m[1], m[2].toLowerCase()]));
  return { names, addressOf };
}

const pythIds = () => new Map([...read("PythIds.sol").matchAll(/bytes32 internal constant (\w+) = (0x[0-9a-f]{64});/g)].map((m) => [m[1], m[2]]));

/// The coins whose Pyth feed PythIds.sol does not name, each with the coin whose feed it is, as `script/PriceFeeds.sol`
/// named it until the factory stopped reading prices.
const FEEDS_OFF_PYTHIDS = Object.freeze({
  BTCB: "0xe62df6c8b4a85fe1a67db44dc12de5db330f7ac66b72dc658afedf0f4a415b43", // BTC's: Pyth has no BTCB feed
  ZEC: "0xbe9b59d178f0d6a97ab4c343bff2aa69caa1eaae3e9048a65788c529b125bb24", // ZEC's
  BCH: "0x3dd2b63686a450ec7290df3a1e0b583c0481f651351edfa7636f39aed55cf8a3", // BCH's
  ASTER: "0xa903b5a82cb572397e3d47595d2889cf80513f5b4cf7a36b513ae10cc8b1e338", // ASTER's
  STABLE: "0x98d7f32f2c26ea94c79a15df45239b7c2e04368e46f49fdbf06dd5e449374e64", // STABLE's
  CBBTC: "0x2817d7bfe5c64b8ea956e9a26f573ef64e72e4d7891f2d6af9bcc93f7aff9a97", // cbBTC's own
  CBETH: "0x15ecddd26d49e1a8f1de9376ebebc03916ede873447c1255d2d5891b92ce5717", // cbETH's own
  CBDOGE: "0xdcef50dd0a4cd2dcc17e45df1676dcb336a11a61c69df7a0299b0150c672d25c", // DOGE's
});

test("BNB Chain's price ids are its list's, in order: each coin at its feed, each Ondo token at its Ethereum twin's", () => {
  const { names, addressOf } = listOf("BnbChainAddresses.sol");
  const ethereum = listOf("MainnetAddresses.sol").addressOf;
  const ids = pythIds();
  // the coin's own feed where PythIds.sol names it under another name
  const feedName = { WBNB: "BNB", ETH: "WETH" };
  assert.equal(names.length, 366);
  assert.deepEqual(Object.keys(BNB_PRICE_IDS), names.map((n) => addressOf.get(n)), "the list's tokens, in its order");
  for (const name of names) {
    const id = BNB_PRICE_IDS[addressOf.get(name)];
    if (name.endsWith("ON")) assert.equal(id, MAINNET_PRICE_IDS[ethereum.get(name)], `${name} takes its Ethereum twin's id`);
    else assert.equal(id, ids.get(feedName[name] ?? name) ?? FEEDS_OFF_PYTHIDS[name], `${name} is at its coin's feed`);
  }
  assert.equal(Object.values(BNB_PRICE_IDS).filter((id) => SHARE_PRICED_IDS.includes(id)).length, SHARE_PRICED_IDS.length);
});

test("Base's price ids are its coins', in its list's order, and no stock token's", () => {
  const { names, addressOf } = listOf("BaseAddresses.sol");
  const ids = pythIds();
  // each Coinbase Wrapped coin at its coin's feed where PythIds.sol names it
  const feedName = { CBXRP: "XRP", CBLTC: "LTC", CBADA: "ADA" };
  assert.equal(names.length, 22, "the coins, named one by one before the stocks' loop");
  assert.deepEqual(Object.keys(BASE_PRICE_IDS), names.map((n) => addressOf.get(n)));
  for (const name of names) {
    assert.equal(BASE_PRICE_IDS[addressOf.get(name)], ids.get(feedName[name] ?? name) ?? FEEDS_OFF_PYTHIDS[name], name);
  }
});
