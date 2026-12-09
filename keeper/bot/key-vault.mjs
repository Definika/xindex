// The keeper's key in Azure Key Vault: a secp256k1 key (`EC-HSM`, curve `P-256K`) the vault's HSM holds and signs
// with, so the key never leaves it and no process, image or secret store ever holds it. The keeper signs with it when
// KEEPER_KEY_VAULT_KEY names it, in place of KEEPER_KEY. No dependencies, so the unit tests run without an install:
// `createChain` (bot/chain.mjs) turns what this returns into a viem account, recovering each signature's parity there.
//
// It signs in as the managed identity of the service it runs in (Container Apps or App Service): IDENTITY_ENDPOINT and
// IDENTITY_HEADER are the platform's own, and AZURE_CLIENT_ID names a user-assigned identity. The identity needs the
// vault's Key Vault Crypto User role, which reads the public key and signs, and nothing more.

/// The curve's order; Ethereum takes only a signature whose s is at most half of it (EIP-2).
const N = 0xfffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141n;
const API_VERSION = "7.4";
const VAULT_RESOURCE = "https://vault.azure.net";
/// A token is renewed this long before it expires, so none expires between being read and being used.
const TOKEN_MARGIN_SECONDS = 300;

/// A key's identifier: https://<vault>.vault.azure.net/keys/<name>, with or without its version.
export const KEY_VAULT_KEY = /^https:\/\/[a-z0-9-]{3,24}\.vault\.azure\.net\/keys\/[A-Za-z0-9-]{1,127}(\/[0-9a-f]{32})?$/;

export const base64url = {
  encode: (hex) => Buffer.from(hex.replace(/^0x/, ""), "hex").toString("base64url"),
  decode: (text) => `0x${Buffer.from(text, "base64url").toString("hex")}`,
};

const hex32 = (n) => `0x${n.toString(16).padStart(64, "0")}`;

/// r and s of a 64-byte P1363 signature (r then s, as Key Vault returns ES256K's), s brought to the lower half.
/// Either half is a valid signature of the same hash; Ethereum refuses the upper one.
export function lowS(signature) {
  const raw = signature.replace(/^0x/, "");
  if (raw.length !== 128) throw new Error(`a signature is 64 bytes, not ${raw.length / 2}`);
  const r = BigInt(`0x${raw.slice(0, 64)}`);
  let s = BigInt(`0x${raw.slice(64)}`);
  if (r === 0n || r >= N || s === 0n || s >= N) throw new Error("the signature is out of the curve's range");
  if (s > N / 2n) s = N - s;
  return { r: hex32(r), s: hex32(s) };
}

/// The uncompressed public key (0x04, x, y) of a JSON Web Key, refused unless it is secp256k1.
export function publicKeyOf(jwk) {
  if (jwk?.kty !== "EC-HSM" && jwk?.kty !== "EC") throw new Error(`the key is ${jwk?.kty}, not an EC key`);
  if (jwk.crv !== "P-256K") throw new Error(`the key's curve is ${jwk.crv}, not secp256k1 (P-256K)`);
  const x = base64url.decode(jwk.x ?? "").slice(2);
  const y = base64url.decode(jwk.y ?? "").slice(2);
  if (x.length !== 64 || y.length !== 64) throw new Error("the key's coordinates are not 32 bytes each");
  return `0x04${x}${y}`;
}

/// The settings a Key Vault key needs, from `env`: the problems found, and the identity to sign in as.
export function keyVaultIdentity(env) {
  const problems = [];
  const endpoint = env.IDENTITY_ENDPOINT?.trim();
  const header = env.IDENTITY_HEADER?.trim();
  if (!endpoint || !/^https?:\/\/\S+$/.test(endpoint)) problems.push("KEEPER_KEY_VAULT_KEY needs IDENTITY_ENDPOINT, the managed identity's endpoint");
  if (!header) problems.push("KEEPER_KEY_VAULT_KEY needs IDENTITY_HEADER, the managed identity's header");
  const clientId = env.AZURE_CLIENT_ID?.trim() || null;
  return { problems, identity: { endpoint, header, clientId } };
}

/// The vault's key named `keyId`, signed in as `identity`. `fetch` and `now` (seconds) are injected for the tests.
export function createKeyVault({ keyId, identity, fetch = globalThis.fetch, now = () => Date.now() / 1000, timeoutMs = 10_000 }) {
  let token = null; // { value, expiresOn }
  let kid = null; // the key's identifier with its version, read once, so every signature is that version's

  async function request(url, init, what) {
    const response = await fetch(url, { ...init, signal: AbortSignal.timeout(timeoutMs) });
    const text = await response.text();
    let body = null;
    try {
      body = JSON.parse(text);
    } catch {
      // not JSON: named below by its status alone
    }
    if (!response.ok) {
      const why = body?.error?.message ?? body?.message ?? `HTTP ${response.status}`;
      throw new Error(`${what} failed (${response.status}): ${why}`);
    }
    if (body === null) throw new Error(`${what} answered something that is not JSON`);
    return body;
  }

  async function accessToken() {
    if (token && token.expiresOn - TOKEN_MARGIN_SECONDS > now()) return token.value;
    const url = new URL(identity.endpoint);
    url.searchParams.set("resource", VAULT_RESOURCE);
    url.searchParams.set("api-version", "2019-08-01");
    if (identity.clientId) url.searchParams.set("client_id", identity.clientId);
    const body = await request(url, { headers: { "X-IDENTITY-HEADER": identity.header } }, "the managed identity's token");
    const expiresOn = Number(body.expires_on);
    if (typeof body.access_token !== "string" || !Number.isFinite(expiresOn)) throw new Error("the managed identity answered no token");
    token = { value: body.access_token, expiresOn };
    return token.value;
  }

  const authorized = async () => ({ Authorization: `Bearer ${await accessToken()}` });

  return {
    /// The key's uncompressed public key, of the version that signs from now on.
    async publicKey() {
      const body = await request(`${keyId}?api-version=${API_VERSION}`, { headers: await authorized() }, "reading the key");
      kid = body.key?.kid ?? null;
      if (!kid) throw new Error("the vault named no key version");
      return publicKeyOf(body.key);
    },
    /// The vault's signature of a 32-byte hash, s in the lower half. Its parity is the caller's to recover.
    async sign(hash) {
      if (!kid) throw new Error("read the public key before signing: it fixes the key's version");
      if (!/^0x[0-9a-fA-F]{64}$/.test(hash)) throw new Error("a hash to sign is 32 bytes");
      const body = await request(
        `${kid}/sign?api-version=${API_VERSION}`,
        {
          method: "POST",
          headers: { ...(await authorized()), "Content-Type": "application/json" },
          body: JSON.stringify({ alg: "ES256K", value: base64url.encode(hash) }),
        },
        "signing",
      );
      if (typeof body.value !== "string") throw new Error("the vault returned no signature");
      return lowS(base64url.decode(body.value));
    },
  };
}
