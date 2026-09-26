const assert = require("node:assert/strict");
const {KujoEmailClient, KujoEmailError} = require(process.argv[2]);

async function main() {
  let cases = 0;
  let credentialCases = 0;
  let credentialCalls = 0;
  const marker = "synthetic-credential-marker";
  for (const credential of [null, 123, [], "", " ", marker + "\r\nInjected: yes", marker + "\t", marker + "\x00", marker + "\x7f", marker + "é", marker + "🙂"]) {
    assert.throws(() => new KujoEmailClient("https://example.test", credential, async () => { credentialCalls++; }), error => {
      assert(error instanceof KujoEmailError);
      assert.equal(error.code, "EMAIL_SDK_CLIENT_INVALID");
      assert(!error.stack.includes(marker));
      return true;
    });
    credentialCases++;
  }
  for (const base of [null, 123, []]) {
    assert.throws(() => new KujoEmailClient(base, "fixture"), error => error.code === "EMAIL_SDK_CLIENT_INVALID");
  }
  assert.equal(credentialCalls, 0);
  async function denied(payload, status, code) {
    const client = new KujoEmailClient("https://example.test", "fixture", async () => ({status, async text() { return JSON.stringify(payload); }}));
    await assert.rejects(client.trace("em_msg_fixture"), error => {
      assert(error instanceof KujoEmailError);
      assert.equal(error.code, code);
      assert.equal(error.message, code);
      assert(Buffer.byteLength(error.message) <= 128);
      return true;
    });
    cases++;
  }
  for (const ok of [null, 0, 1, "false", [], {}]) {
    await denied({schema: "dev.kujolang.email.api.v1", ok}, 200, "EMAIL_SDK_RESPONSE_SCHEMA_INVALID");
  }
  for (const data of [null, [], 1, "text", {result: null}, {result: []}, {result: {code: {private: "fixture"}}},
                     {result: {code: "BAD\nCONTROL"}}, {result: {code: "X".repeat(129)}}]) {
    await denied({schema: "dev.kujolang.email.api.v1", ok: false, data}, 400, "EMAIL_SDK_REQUEST_FAILED");
  }
  await denied({schema: "dev.kujolang.email.api.v1", ok: false, data: {result: {code: "EMAIL_AUTH_INVALID"}}}, 401, "EMAIL_AUTH_INVALID");
  let calls = 0;
  const client = new KujoEmailClient("https://example.test", "fixture", async () => { calls++; throw Error("unexpected transport"); });
  for (const id of ["em_msg_", "em_msg_x/../../queue/status?ignored=", "em_msg_x%2ftrace", "em_msg_x#fragment", "em_msg_x\n", "em_msg_" + "x".repeat(122), null]) {
    await assert.rejects(client.trace(id), error => error instanceof KujoEmailError && error.code === "EMAIL_SDK_MESSAGE_ID_INVALID");
  }
  assert.equal(calls, 0);
  const oversized = new KujoEmailClient("https://example.test", "fixture", async () => ({status:200, async text() {
    return JSON.stringify({schema:"dev.kujolang.email.api.v1",ok:true,data:{value:"é".repeat(4*1024*1024)}});
  }}));
  await assert.rejects(oversized.trace("em_msg_fixture"), error => error.code === "EMAIL_SDK_RESPONSE_TOO_LARGE");
  console.log(JSON.stringify({passed: true, envelope_cases: cases, trace_transport_calls: calls, credential_negatives: credentialCases, credential_transport_calls: credentialCalls, error_bytes_max: 128}));
}
main().catch(error => { console.error(error); process.exitCode = 1; });
