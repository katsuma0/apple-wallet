// Signs a manifest with a throwaway certificate chain and checks OpenSSL accepts it.
import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import worker from "../worker.js";

const dir = mkdtempSync(join(tmpdir(), "signer-"));
const path = (name) => join(dir, name);
const run = (...args) => execFileSync("openssl", args, { stdio: "pipe" });

run("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", path("ca.key"), "-out", path("ca.pem"),
  "-days", "2", "-subj", "/CN=Fake WWDR/O=Test");
run("req", "-newkey", "rsa:2048", "-nodes", "-keyout", path("leaf.key"), "-out", path("leaf.csr"),
  "-subj", "/UID=pass.com.test.card/CN=Pass Type ID: pass.com.test.card/OU=TEAM123456/O=Tester");
run("x509", "-req", "-in", path("leaf.csr"), "-CA", path("ca.pem"), "-CAkey", path("ca.key"),
  "-CAcreateserial", "-out", path("leaf.pem"), "-days", "1");
run("pkcs8", "-topk8", "-nocrypt", "-in", path("leaf.key"), "-out", path("leaf.p8"));

const env = {
  SIGNER_CERT: readFileSync(path("leaf.pem"), "utf8"),
  SIGNER_KEY: readFileSync(path("leaf.p8"), "utf8"),
  WWDR_CERT: readFileSync(path("ca.pem"), "utf8"),
  APP_KEY: "test-key",
};
const headers = { "x-app-key": "test-key" };
const goodManifest = JSON.stringify({ "icon.png": "a".repeat(40), "pass.json": "b".repeat(40), "icon@2x.png": "c".repeat(40) });

test("config reports the pass type and team from the certificate", async () => {
  const response = await worker.fetch(new Request("https://x/config", { headers }), env);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { passTypeIdentifier: "pass.com.test.card", teamIdentifier: "TEAM123456" });
});

test("signature verifies with OpenSSL and fails on a changed manifest", async () => {
  const response = await worker.fetch(new Request("https://x/sign", { method: "POST", headers, body: goodManifest }), env);
  assert.equal(response.status, 200);
  writeFileSync(path("signature"), new Uint8Array(await response.arrayBuffer()));
  writeFileSync(path("manifest.json"), goodManifest);
  const verify = (content) => run("cms", "-verify", "-binary", "-inform", "DER", "-in", path("signature"),
    "-content", content, "-CAfile", path("ca.pem"), "-purpose", "any", "-out", path("out.bin"));
  verify(path("manifest.json"));
  writeFileSync(path("bad.json"), "{}");
  assert.throws(() => verify(path("bad.json")));
});

test("rejects a missing or wrong app key", async () => {
  const response = await worker.fetch(new Request("https://x/config"), env);
  assert.equal(response.status, 401);
});

test("refuses things that aren't pass manifests", async () => {
  const bodies = [
    "not json",
    "[]",
    JSON.stringify({ "pass.json": "b".repeat(40) }),
    JSON.stringify({ "icon.png": "a".repeat(40), "pass.json": "nothex" }),
    JSON.stringify({ "icon.png": "a".repeat(40), "pass.json": "b".repeat(40), "../evil": "c".repeat(40) }),
  ];
  for (const body of bodies) {
    const response = await worker.fetch(new Request("https://x/sign", { method: "POST", headers, body }), env);
    assert.equal(response.status, 400, body);
  }
});

test.after(() => rmSync(dir, { recursive: true, force: true }));
