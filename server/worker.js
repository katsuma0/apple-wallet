// Wallet Maker signing service. Runs as a Cloudflare Worker.
//
// The app builds the whole pass on the phone, then sends only manifest.json here: a list of file
// names and their SHA-1 fingerprints. Photos and pass text never leave the phone. This service
// signs that manifest with your Pass Type ID certificate and sends back the `signature` file.
//
// Secrets (set with `npx wrangler secret put NAME`):
//   SIGNER_CERT  your Pass Type ID certificate, PEM
//   SIGNER_KEY   its private key, unencrypted PKCS#8 PEM ("BEGIN PRIVATE KEY")
//   WWDR_CERT    Apple's WWDR intermediate that issued SIGNER_CERT, PEM
//   APP_KEY      optional shared key the app sends in the x-app-key header

const MAX_MANIFEST_BYTES = 32 * 1024;
const MAX_FILES = 120;

export default {
  async fetch(request, env) {
    try {
      return await handle(request, env);
    } catch (error) {
      return json({ error: "Signing service error." }, 500);
    }
  },
};

async function handle(request, env) {
  const url = new URL(request.url);

  if (env.APP_KEY && request.headers.get("x-app-key") !== env.APP_KEY) {
    return json({ error: "Wrong app key." }, 401);
  }

  const certificate = pemToDer(env.SIGNER_CERT);
  const info = certificateInfo(certificate);

  if (request.method === "GET" && url.pathname === "/config") {
    return json({ passTypeIdentifier: info.userID, teamIdentifier: info.organizationalUnit });
  }

  if (request.method === "POST" && url.pathname === "/sign") {
    const body = new Uint8Array(await request.arrayBuffer());
    if (body.length === 0 || body.length > MAX_MANIFEST_BYTES) {
      return json({ error: "Manifest is empty or too big." }, 413);
    }
    const problem = checkManifest(body);
    if (problem) return json({ error: problem }, 400);

    const signature = await detachedSignature(body, certificate, pemToDer(env.WWDR_CERT), info, env.SIGNER_KEY);
    return new Response(signature, {
      headers: { "content-type": "application/pkcs7-signature", "cache-control": "no-store" },
    });
  }

  return json({ error: "Not found." }, 404);
}

/// Only sign things shaped like a real pass manifest.
function checkManifest(bytes) {
  let manifest;
  try {
    manifest = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
  } catch {
    return "Manifest isn't JSON.";
  }
  if (!manifest || typeof manifest !== "object" || Array.isArray(manifest)) return "Manifest must be an object.";
  const names = Object.keys(manifest);
  if (names.length === 0 || names.length > MAX_FILES) return "Wrong number of files.";
  if (!("pass.json" in manifest) || !("icon.png" in manifest)) return "A pass needs pass.json and icon.png.";
  for (const name of names) {
    if (!/^[A-Za-z0-9@._\-/]{1,100}$/.test(name) || name.includes("..") || name.startsWith("/")) {
      return "Bad file name in manifest.";
    }
    if (typeof manifest[name] !== "string" || !/^[0-9a-f]{40}$/.test(manifest[name])) {
      return "Bad file hash in manifest.";
    }
  }
  return null;
}

// MARK: CMS (PKCS #7) detached signature, the same shape the app builds on the phone.

const OID = {
  signedData: "1.2.840.113549.1.7.2",
  data: "1.2.840.113549.1.7.1",
  sha256: "2.16.840.1.101.3.4.2.1",
  rsaEncryption: "1.2.840.113549.1.1.1",
  contentType: "1.2.840.113549.1.9.3",
  messageDigest: "1.2.840.113549.1.9.4",
  signingTime: "1.2.840.113549.1.9.5",
};

export async function detachedSignature(content, certificate, intermediate, info, keyPem, now = new Date()) {
  const digestAlgorithm = seq([oid(OID.sha256), NULL]);
  const digest = new Uint8Array(await crypto.subtle.digest("SHA-256", content));

  const attributes = setOf([
    seq([oid(OID.contentType), setOf([oid(OID.data)])]),
    seq([oid(OID.signingTime), setOf([utcTime(now)])]),
    seq([oid(OID.messageDigest), setOf([octet(digest)])]),
  ]);

  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(keyPem),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  // The signature covers the attributes as a plain SET. Inside SignerInfo the same bytes wear an [0] tag.
  const signature = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, attributes));
  const tagged = attributes.slice();
  tagged[0] = 0xa0;

  const signerInfo = seq([
    int1(1),
    seq([info.issuerRaw, info.serialRaw]),
    digestAlgorithm,
    tagged,
    seq([oid(OID.rsaEncryption), NULL]),
    octet(signature),
  ]);

  const signedData = seq([
    int1(1),
    setOf([digestAlgorithm]),
    seq([oid(OID.data)]),
    tlv(0xa0, concat([certificate, intermediate])),
    setOf([signerInfo]),
  ]);

  return seq([oid(OID.signedData), tlv(0xa0, signedData)]);
}

// MARK: Certificates

export function certificateInfo(der) {
  const certificate = parse(der, 0).element;
  const tbs = children(certificate)[0];
  let fields = children(tbs);
  if (fields[0].tag === 0xa0) fields = fields.slice(1);
  const names = {};
  for (const rdn of children(fields[4])) {
    for (const attribute of children(rdn)) {
      const [type, value] = children(attribute);
      names[hex(type.content)] = new TextDecoder().decode(value.content);
    }
  }
  return {
    serialRaw: fields[0].raw,
    issuerRaw: fields[2].raw,
    commonName: names["550403"],
    organizationalUnit: names["55040b"],
    userID: names["0992268993f22c640101"],
  };
}

export function pemToDer(pem) {
  if (!pem) throw new Error("missing PEM");
  const base64 = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  return Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
}

// MARK: DER

function tlv(tag, content) {
  const length = content.length;
  let header;
  if (length < 0x80) {
    header = [tag, length];
  } else {
    const bytes = [];
    for (let n = length; n > 0; n = Math.floor(n / 256)) bytes.unshift(n & 0xff);
    header = [tag, 0x80 | bytes.length, ...bytes];
  }
  return concat([Uint8Array.from(header), content]);
}

const NULL = Uint8Array.from([0x05, 0x00]);
const seq = (parts) => tlv(0x30, concat(parts));
const octet = (bytes) => tlv(0x04, bytes);
const int1 = (value) => tlv(0x02, Uint8Array.from([value]));

function setOf(parts) {
  const sorted = parts.slice().sort((a, b) => {
    for (let i = 0; i < Math.min(a.length, b.length); i++) if (a[i] !== b[i]) return a[i] - b[i];
    return a.length - b.length;
  });
  return tlv(0x31, concat(sorted));
}

function oid(dotted) {
  const parts = dotted.split(".").map(Number);
  const body = [parts[0] * 40 + parts[1]];
  for (const part of parts.slice(2)) {
    const chunk = [part & 0x7f];
    for (let rest = Math.floor(part / 128); rest > 0; rest = Math.floor(rest / 128)) chunk.unshift((rest & 0x7f) | 0x80);
    body.push(...chunk);
  }
  return tlv(0x06, Uint8Array.from(body));
}

function utcTime(date) {
  const pad = (n) => String(n).padStart(2, "0");
  const text =
    pad(date.getUTCFullYear() % 100) + pad(date.getUTCMonth() + 1) + pad(date.getUTCDate()) +
    pad(date.getUTCHours()) + pad(date.getUTCMinutes()) + pad(date.getUTCSeconds()) + "Z";
  return tlv(0x17, new TextEncoder().encode(text));
}

function parse(bytes, start) {
  const tag = bytes[start];
  let offset = start + 1;
  let length = bytes[offset++];
  if (length & 0x80) {
    const count = length & 0x7f;
    length = 0;
    for (let i = 0; i < count; i++) length = length * 256 + bytes[offset++];
  }
  const end = offset + length;
  if (end > bytes.length) throw new Error("truncated DER");
  return { element: { tag, content: bytes.slice(offset, end), raw: bytes.slice(start, end) }, next: end };
}

function children(element) {
  const out = [];
  for (let offset = 0; offset < element.content.length; ) {
    const { element: child, next } = parse(element.content, offset);
    out.push(child);
    offset = next;
  }
  return out;
}

function concat(parts) {
  const out = new Uint8Array(parts.reduce((sum, p) => sum + p.length, 0));
  let offset = 0;
  for (const part of parts) {
    out.set(part, offset);
    offset += part.length;
  }
  return out;
}

const hex = (bytes) => Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");

function json(value, status = 200) {
  return new Response(JSON.stringify(value), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store" },
  });
}
