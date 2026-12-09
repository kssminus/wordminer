const JWKS = "https://firebaseappcheck.googleapis.com/v1/jwks";
const MAX_CACHE_MS = 6 * 60 * 60 * 1000;
const FORCED_REFRESH_GAP_MS = 30_000;
const decoder = new TextDecoder("utf-8", { fatal: true });

function bytes(segment) {
  if (!/^[A-Za-z0-9_-]+$/.test(segment)) throw new Error("Invalid encoding");
  const base64 = segment.replaceAll("-", "+").replaceAll("_", "/");
  const decoded = atob(base64);
  if (btoa(decoded).replace(/=+$/, "") !== base64) throw new Error("Invalid encoding");
  return Uint8Array.from(decoded, (value) => value.charCodeAt(0));
}

function object(segment) {
  const value = JSON.parse(decoder.decode(bytes(segment)));
  if (!value || typeof value !== "object" || Array.isArray(value)) throw new Error("Invalid JWT");
  return value;
}

export function appCheckVerifier({ projectNumber, appId, fetcher = fetch, now = Date.now }) {
  if (typeof projectNumber !== "string" || !/^[1-9][0-9]{0,19}$/.test(projectNumber) ||
      typeof appId !== "string" || !new RegExp(`^1:${projectNumber}:android:[a-f0-9]+$`).test(appId)) {
    return null;
  }
  const issuer = `https://firebaseappcheck.googleapis.com/${projectNumber}`;
  const audience = `projects/${projectNumber}`;
  let keys = new Map();
  let validUntil = 0;
  let lastRefresh = -Infinity;
  let pending;

  async function refresh() {
    lastRefresh = now();
    const result = await fetcher(JWKS, { redirect: "error", signal: AbortSignal.timeout(4000) });
    if (!result.ok) throw new Error("JWKS unavailable");
    const jwks = await result.json();
    if (!Array.isArray(jwks?.keys) || jwks.keys.length > 32) throw new Error("Invalid JWKS");
    const imported = new Map();
    for (const key of jwks.keys) {
      if (typeof key?.kid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(key.kid) ||
          key.kty !== "RSA" || (key.alg && key.alg !== "RS256") || (key.use && key.use !== "sig") ||
          typeof key.n !== "string" || bytes(key.n).length < 256) continue;
      if (imported.has(key.kid)) throw new Error("Duplicate JWKS key");
      imported.set(key.kid, await crypto.subtle.importKey("jwk", key, {
        name: "RSASSA-PKCS1-v1_5", hash: "SHA-256",
      }, false, ["verify"]));
    }
    if (!imported.size) throw new Error("Empty JWKS");
    const seconds = result.headers.get("cache-control")?.match(/(?:^|,)\s*max-age=(\d+)/i)?.[1];
    const age = Number(result.headers.get("age") ?? 0);
    const ttl = seconds === undefined ? 3600 : Math.max(0, Number(seconds) - (Number.isFinite(age) ? age : 0));
    keys = imported;
    validUntil = now() + Math.min(MAX_CACHE_MS, 1000 * ttl);
    return imported;
  }

  async function getKey(kid) {
    if (now() < validUntil && keys.has(kid)) return keys.get(kid);
    if (!pending && now() - lastRefresh >= FORCED_REFRESH_GAP_MS) {
      pending = refresh().finally(() => { pending = undefined; });
    }
    return pending ? (await pending).get(kid) : undefined;
  }

  return async (token) => {
    try {
      if (!token || token.length > 4096) return false;
      const parts = token.split(".");
      if (parts.length !== 3) return false;
      const [headerPart, claimsPart, signaturePart] = parts;
      const header = object(headerPart);
      if (header.alg !== "RS256" || header.typ !== "JWT" || Object.hasOwn(header, "crit") ||
          typeof header.kid !== "string" || !/^[A-Za-z0-9_-]{1,128}$/.test(header.kid)) return false;
      const claims = object(claimsPart);
      const seconds = Math.floor(now() / 1000);
      if (claims.iss !== issuer || claims.sub !== appId ||
          !(claims.aud === audience || (Array.isArray(claims.aud) && claims.aud.includes(audience))) ||
          !Number.isSafeInteger(claims.exp) || claims.exp <= seconds ||
          (claims.iat !== undefined && (!Number.isSafeInteger(claims.iat) || claims.iat > seconds + 60)) ||
          (claims.nbf !== undefined && (!Number.isSafeInteger(claims.nbf) || claims.nbf > seconds))) return false;
      const publicKey = await getKey(header.kid);
      if (!publicKey) return false;
      return await crypto.subtle.verify("RSASSA-PKCS1-v1_5", publicKey, bytes(signaturePart),
        new TextEncoder().encode(`${headerPart}.${claimsPart}`));
    } catch {
      return false;
    }
  };
}
