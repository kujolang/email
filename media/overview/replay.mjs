import { execFileSync, spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import assert from "node:assert/strict";
const dir = mkdtempSync(join(tmpdir(), "mailroom-"));
const env = {
  PATH: process.env.PATH,
  HOME: dir,
  KUJO_BIN: process.env.KUJO_BIN || "kujo",
  KUJO_EMAIL_STATE_DIR: join(dir, "state"),
  KUJO_EMAIL_NOW: "2026-08-31T00:00:00Z",
};
const options = { cwd: resolve("../.."), env, encoding: "utf8" };
function email(...args) {
  const r = JSON.parse(
    execFileSync("./bin/kujo-email", [...args, "--compact"], options),
  );
  if (!r.ok) assert.equal(r.data.code, "EMAIL_SUPPRESSED_HARD_BOUNCE");
  return r.data;
}
try {
  const { delivery_mode, live_delivery, readiness } = email(
    "init",
    "example.com",
  );
  assert.deepEqual([delivery_mode, live_delivery], ["local", false]);
  const mcp = JSON.parse(
    execFileSync("./bin/kujo-email-mcp", ["--self-check"], options),
  );
  assert.equal(mcp.tool_count, 10);
  const send = (key) =>
    email(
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
      "Your order is ready",
      "--idempotency-key",
      key,
    );
  const first = send("order-123"),
    retry = send("order-123");
  assert.equal(first.internet_delivery, false);
  assert.ok(retry.idempotent_replay && retry.message_id === first.message_id);
  const queue = email("queue", "status").states;
  assert.deepEqual(queue, [{ state: "QUEUED", count: 1 }]);
  const file = join(dir, "hard.dsn");
  writeFileSync(
    file,
    readFileSync("../../tests/dsn_hard.fixture", "utf8")
      .replace("__MESSAGE_ID__", first.message_id)
      .replace("__RECIPIENT__", "customer@example.net")
      .replace(/\r?\n/g, "\r\n"),
  );
  const { category, diagnostic, permanent } = email(
    "feedback",
    "ingest-dsn",
    "--file",
    file,
  ).report.bounces[0];
  const { suppressed, code } = send("order-124");
  assert.equal(code, "EMAIL_SUPPRESSED_HARD_BOUNCE");
  const trace = email("trace", first.message_id);
  const events = trace.events.map((e) => e.event_type);
  assert.equal(trace.body_included, false);
  assert.equal(events.length, 6);
  const { state, limits, metrics, reason_codes } = email(
    ..."reputation evaluate --domain example.com --attempted 1000 --accepted 750 --deferred 200 --hard-bounces 0 --complaints 0 --auth-failures 0 --prior-baseline-attempted 1000 --healthy-windows 0".split(
      " ",
    ),
  ).result;
  assert.deepEqual([state, limits.concurrency], ["THROTTLED", 5]);
  const report = spawnSync(
    env.KUJO_BIN,
    ["doctor", "email", "--json"],
    options,
  );
  const doctor = JSON.parse(report.stdout);
  assert.equal(report.status, 1);
  assert.equal(doctor.production_send_enabled, false);
  const proof = {
    setup: { delivery_mode, live_delivery, readiness },
    tools: mcp.tools,
    receipt: {
      state: first.state,
      idempotent_replay: retry.idempotent_replay,
      queue,
    },
    bounce: { category, diagnostic, permanent, suppressed, code },
    trace: { events, body_included: trace.body_included },
    plan: { state, limits, metrics, reason_codes },
    doctor: {
      production_send_enabled: doctor.production_send_enabled,
      failed: doctor.checks
        .filter((c) => c.status === "fail")
        .map((c) => c.label),
    },
  };
  if (process.argv.includes("--record"))
    writeFileSync("proof.json", JSON.stringify(proof, null, 2) + "\n");
  assert.deepEqual(proof, JSON.parse(readFileSync("proof.json")));
  console.log(
    "Verified setup, tools, retry, suppression, trace, throttle plan and readiness",
  );
} finally {
  rmSync(dir, { recursive: true, force: true });
}
