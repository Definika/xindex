// The keeper's Key Vault key (bot/key-vault.mjs): its settings, the managed identity's token, the vault's two calls,
// and the signature's lower half. test/harness/key-vault.test.mjs signs a transaction through it with a real key.
import { test } from "node:test";
import assert from "node:assert/strict";
import { parseConfig } from "../../bot/config.mjs";
import { base64url, createKeyVault, lowS, publicKeyOf } from "../../bot/key-vault.mjs";

const N = 0xfffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141n;
const KEY_ID = "https://xindex-kv-abc.vault.azure.net/keys/keeper-signer";
const KID = `${KEY_ID}/0123456789abcdef0123456789abcdef`;
const IDENTITY = { endpoint: "http://localhost:42356/msi/token", header: "header-secret", clientId: "client-1" };
const X = "11".repeat(32);
const Y = "22".repeat(32);
const hex32 = (n) => n.toString(16).padStart(64, "0");

/// A fake of the identity endpoint and the vault: records every request and answers as Azure does.
function fakeAzure({ signature = `${hex32(5n)}${hex32(7n)}`, expiresIn = 3600, now = () => 1_000_000, fail = null } = {}) {
  const calls = [];
  const fetch = async (url, init = {}) => {
    const u = new URL(url);
    calls.push({ url: u, init });
    const json = (status, body) => ({ ok: status < 300, status, text: async () => JSON.stringify(body) });
    if (fail && fail(u)) return json(403, { error: { code: "Forbidden", message: "The user does not have keys sign permission" } });
    if (u.pathname === "/msi/token") return json(200, { access_token: `token-${calls.length}`, expires_on: String(now() + expiresIn) });
    if (u.pathname === "/keys/keeper-signer") {
      return json(200, { key: { kid: KID, kty: "EC-HSM", crv: "P-256K", x: base64url.encode(X), y: base64url.encode(Y) } });
    }
    if (u.pathname.endsWith("/sign")) return json(200, { kid: KID, value: base64url.encode(signature) });
    return json(404, { error: { message: "no such route" } });
  };
  return { calls, fetch };
}

test("a signature's s is brought to the curve's lower half, and its r kept", () => {
  const low = lowS(`0x${hex32(5n)}${hex32(7n)}`);
  assert.deepEqual(low, { r: `0x${hex32(5n)}`, s: `0x${hex32(7n)}` });
  const high = lowS(`0x${hex32(5n)}${hex32(N - 7n)}`);
  assert.equal(high.s, `0x${hex32(7n)}`, "N - s is the same signature's lower half");
  assert.equal(lowS(`0x${hex32(5n)}${hex32(N / 2n)}`).s, `0x${hex32(N / 2n)}`, "half of N is already the lower half");
  assert.throws(() => lowS(`0x${hex32(5n)}`), /64 bytes, not 32/);
  assert.throws(() => lowS(`0x${hex32(0n)}${hex32(7n)}`), /out of the curve's range/);
  assert.throws(() => lowS(`0x${hex32(5n)}${hex32(N)}`), /out of the curve's range/);
});

test("the public key is a secp256k1 key's, uncompressed; any other curve is refused", () => {
  const jwk = { kty: "EC-HSM", crv: "P-256K", x: base64url.encode(X), y: base64url.encode(Y) };
  assert.equal(publicKeyOf(jwk), `0x04${X}${Y}`);
  assert.throws(() => publicKeyOf({ ...jwk, crv: "P-256" }), /not secp256k1/);
  assert.throws(() => publicKeyOf({ ...jwk, kty: "RSA-HSM" }), /not an EC key/);
  assert.throws(() => publicKeyOf({ ...jwk, x: base64url.encode("11".repeat(31)) }), /not 32 bytes/);
});

test("the vault's key is read once with its version, and every signature is asked of that version", async () => {
  const azure = fakeAzure();
  const vault = createKeyVault({ keyId: KEY_ID, identity: IDENTITY, fetch: azure.fetch, now: () => 1_000_000 });
  await assert.rejects(vault.sign(`0x${"ab".repeat(32)}`), /read the public key before signing/);
  assert.equal(await vault.publicKey(), `0x04${X}${Y}`);
  const hash = `0x${"ab".repeat(32)}`;
  assert.deepEqual(await vault.sign(hash), { r: `0x${hex32(5n)}`, s: `0x${hex32(7n)}` });

  const [token, read, sign] = azure.calls;
  assert.equal(token.url.searchParams.get("resource"), "https://vault.azure.net");
  assert.equal(token.url.searchParams.get("client_id"), "client-1");
  assert.equal(token.init.headers["X-IDENTITY-HEADER"], "header-secret");
  assert.equal(read.url.href, `${KEY_ID}?api-version=7.4`);
  assert.equal(read.init.headers.Authorization, "Bearer token-1");
  assert.equal(sign.url.href, `${KID}/sign?api-version=7.4`, "the version read, not the latest");
  assert.equal(sign.init.method, "POST");
  assert.deepEqual(JSON.parse(sign.init.body), { alg: "ES256K", value: base64url.encode(hash) });
  assert.equal(azure.calls.length, 3, "the token is reused");
  await assert.rejects(vault.sign("0xab"), /32 bytes/);
});

test("the token is renewed five minutes before it expires, not after", async () => {
  let clock = 1_000_000;
  const azure = fakeAzure({ expiresIn: 600, now: () => clock });
  const vault = createKeyVault({ keyId: KEY_ID, identity: { ...IDENTITY, clientId: null }, fetch: azure.fetch, now: () => clock });
  await vault.publicKey();
  assert.equal(azure.calls[0].url.searchParams.has("client_id"), false, "a system-assigned identity names no client");
  clock += 299;
  await vault.sign(`0x${"ab".repeat(32)}`);
  assert.equal(azure.calls.filter((c) => c.url.pathname === "/msi/token").length, 1);
  clock += 2;
  await vault.sign(`0x${"ab".repeat(32)}`);
  assert.equal(azure.calls.filter((c) => c.url.pathname === "/msi/token").length, 2);
});

test("a high s from the vault comes back in the lower half, and a refusal is named with its status", async () => {
  const vault = createKeyVault({ keyId: KEY_ID, identity: IDENTITY, fetch: fakeAzure({ signature: `${hex32(5n)}${hex32(N - 7n)}` }).fetch });
  await vault.publicKey();
  assert.equal((await vault.sign(`0x${"ab".repeat(32)}`)).s, `0x${hex32(7n)}`);

  const refused = createKeyVault({ keyId: KEY_ID, identity: IDENTITY, fetch: fakeAzure({ fail: (u) => u.pathname.endsWith("/sign") }).fetch });
  await refused.publicKey();
  await assert.rejects(refused.sign(`0x${"ab".repeat(32)}`), /signing failed \(403\): The user does not have keys sign permission/);
});

const VALID = {
  RPC_URL: "https://rpc.example",
  FACTORY: `0x${"11".repeat(20)}`,
  EXECUTOR: `0x${"22".repeat(20)}`,
  PYTH_API_KEY: "secret",
};
const VAULT = { KEEPER_KEY_VAULT_KEY: KEY_ID, IDENTITY_ENDPOINT: IDENTITY.endpoint, IDENTITY_HEADER: "h", AZURE_CLIENT_ID: "client-1" };

test("KEEPER_KEY_VAULT_KEY stands in for KEEPER_KEY, with the managed identity it signs in as", () => {
  const c = parseConfig({ ...VALID, ...VAULT });
  assert.equal(c.keeperKey, null);
  assert.deepEqual(c.keyVault, { keyId: KEY_ID, identity: { endpoint: IDENTITY.endpoint, header: "h", clientId: "client-1" } });
  assert.equal(parseConfig({ ...VALID, KEEPER_KEY: `0x${"ab".repeat(32)}` }).keyVault, null);
});

test("one key only, a vault key's URL, and the identity it needs", () => {
  assert.throws(() => parseConfig(VALID), /KEEPER_KEY is required/);
  assert.throws(() => parseConfig({ ...VALID, ...VAULT, KEEPER_KEY: `0x${"ab".repeat(32)}` }), /both set: name one key/);
  assert.throws(() => parseConfig({ ...VALID, ...VAULT, KEEPER_KEY_VAULT_KEY: "https://evil.example/keys/k" }), /must be a Key Vault key's URL/);
  assert.throws(() => parseConfig({ ...VALID, ...VAULT, IDENTITY_ENDPOINT: "" }), /needs IDENTITY_ENDPOINT/);
  assert.throws(() => parseConfig({ ...VALID, ...VAULT, IDENTITY_HEADER: "" }), /needs IDENTITY_HEADER/);
  assert.doesNotThrow(() => parseConfig({ ...VALID, ...VAULT, KEEPER_KEY_VAULT_KEY: `${KEY_ID}/0123456789abcdef0123456789abcdef` }));
});
