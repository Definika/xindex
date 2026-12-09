// The keeper's Key Vault account (bot/chain.mjs `keeperAccount` over bot/key-vault.mjs) signing real transactions: a
// fake identity endpoint and vault answer as Azure's do, the vault's HSM played by a secp256k1 key the test holds. It
// imports viem, so it needs the keeper's dependencies (`npm ci` in keeper/) and the executor's build (`forge build
// --root keeper`, which bot/chain.mjs loads); CI's unit step, which installs nothing, does not run it:
//   node --test keeper/test/harness/*.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { recoverTransactionAddress } from "viem";
import { privateKeyToAccount, sign } from "viem/accounts";
import { keeperAccount } from "../../bot/chain.mjs";
import { base64url, createKeyVault } from "../../bot/key-vault.mjs";

const N = 0xfffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141n;
const PRIVATE_KEY = `0x${"4c".repeat(32)}`;
const KEY_ID = "https://xindex-kv-abc.vault.azure.net/keys/keeper-signer";
const KID = `${KEY_ID}/0123456789abcdef0123456789abcdef`;
const IDENTITY = { endpoint: "http://localhost:42356/msi/token", header: "h", clientId: null };

/// Azure's identity endpoint and vault, signing with PRIVATE_KEY; `highS` answers every signature in the upper half,
/// as an HSM may.
function fakeAzure({ highS = false } = {}) {
  const local = privateKeyToAccount(PRIVATE_KEY);
  const pub = local.publicKey.slice(4); // 0x04 dropped: x then y
  let signatures = 0;
  const fetch = async (url, init = {}) => {
    const u = new URL(url);
    const json = (body) => ({ ok: true, status: 200, text: async () => JSON.stringify(body) });
    if (u.pathname === "/msi/token") return json({ access_token: "t", expires_on: String(Math.floor(Date.now() / 1000) + 3600) });
    if (u.href === `${KEY_ID}?api-version=7.4`) {
      return json({ key: { kid: KID, kty: "EC-HSM", crv: "P-256K", x: base64url.encode(pub.slice(0, 64)), y: base64url.encode(pub.slice(64)) } });
    }
    if (u.href === `${KID}/sign?api-version=7.4`) {
      const { alg, value } = JSON.parse(init.body);
      assert.equal(alg, "ES256K");
      const { r, s } = await sign({ hash: base64url.decode(value), privateKey: PRIVATE_KEY });
      const out = highS ? `0x${(N - BigInt(s)).toString(16).padStart(64, "0")}` : s;
      signatures += 1;
      return json({ kid: KID, value: base64url.encode(`${r}${out.slice(2)}`) });
    }
    throw new Error(`no such route: ${u.href}`);
  };
  return { fetch, local, signatures: () => signatures };
}

const TX = {
  chainId: 84532,
  type: "eip1559",
  nonce: 7,
  to: `0x${"22".repeat(20)}`,
  data: "0x12345678",
  value: 0n,
  gas: 300_000n,
  maxFeePerGas: 2_000_000_000n,
  maxPriorityFeePerGas: 10_000_000n,
};

for (const highS of [false, true]) {
  test(`a transaction the vault signs is the one the key itself signs${highS ? ", from a signature in the upper half" : ""}`, async () => {
    const azure = fakeAzure({ highS });
    const account = await keeperAccount({}, createKeyVault({ keyId: KEY_ID, identity: IDENTITY, fetch: azure.fetch }));
    assert.equal(account.address, azure.local.address);
    for (const nonce of [7, 8, 9, 10]) {
      const tx = { ...TX, nonce };
      const signed = await account.signTransaction(tx);
      assert.equal(signed, await azure.local.signTransaction(tx), "byte for byte, parity and lower half included");
      assert.equal(await recoverTransactionAddress({ serializedTransaction: signed }), azure.local.address);
    }
    assert.equal(azure.signatures(), 4);
  });
}

test("a vault key that is not the one read refuses to sign", async () => {
  const azure = fakeAzure();
  const other = privateKeyToAccount(`0x${"5d".repeat(32)}`).publicKey;
  const vault = createKeyVault({ keyId: KEY_ID, identity: IDENTITY, fetch: azure.fetch });
  const account = await keeperAccount({}, { publicKey: async () => other, sign: async (hash) => (await vault.publicKey(), vault.sign(hash)) });
  await assert.rejects(account.signTransaction(TX), /recovers to neither parity's address/);
});

test("without a vault the account is the private key's", async () => {
  const account = await keeperAccount({ keeperKey: PRIVATE_KEY, keyVault: null });
  assert.equal(account.address, privateKeyToAccount(PRIVATE_KEY).address);
});
