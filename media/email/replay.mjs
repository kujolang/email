import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import assert from "node:assert/strict";
const dir = mkdtempSync(join(tmpdir(), "receipt-"));
const env = {
  PATH: process.env.PATH,
  HOME: dir,
  KUJO_BIN: process.env.KUJO_BIN || "kujo",
  KUJO_EMAIL_STATE_DIR: join(dir, "state"),
  KUJO_EMAIL_NOW: "2026-08-31T00:00:00Z",
};
function email(...args) {
  const r = JSON.parse(
    execFileSync(resolve("../../bin/kujo-email"), [...args, "--compact"], {
      cwd: resolve("../.."),
      env,
    }),
  );
  assert.equal(r.ok, true);
  return r.data;
}
try {
  const init = email("init", "example.com");
  assert.equal(init.delivery_mode, "local");
  assert.equal(init.live_delivery, false);
  const args = [
    "send",
    "--from",
    "billing@example.com",
    "--to",
    "customer@example.net",
    "--kind",
    "transactional",
    "--subject",
    "Receipt",
    "--text",
    "Thanks for your order",
    "--idempotency-key",
    "order-123",
  ];
  const first = email(...args);
  const retry = email(...args);
  const queue = email("queue", "status");
  assert.equal(first.internet_delivery, false);
  assert.equal(first.state, "QUEUED");
  assert.equal(retry.idempotent_replay, true);
  assert.ok(first.message_id && first.message_id === retry.message_id);
  assert.equal(queue.live_delivery_enabled, false);
  assert.deepEqual(queue.states, [{ count: 1, state: "QUEUED" }]);
  const proof = { args, first, retry, queue };
  if (process.argv.includes("--record"))
    writeFileSync("proof.json", JSON.stringify(proof, null, 2) + "\n");
  const stored = JSON.parse(readFileSync("proof.json"));
  function normalize(p) {
    assert.equal(p.first.message_id, p.retry.message_id);
    return JSON.stringify(p)
      .replaceAll(p.first.message_id, "<message>")
      .replaceAll(p.first.evidence_ref, "<event>");
  }
  assert.equal(normalize(proof), normalize(stored));
  console.log(
    "Verified two equal message IDs, replay flag and one locally queued receipt",
  );
} finally {
  rmSync(dir, { recursive: true, force: true });
}
