import {KujoEmailClient, KujoEmailError} from "../sdk/typescript/index";

const equal = (actual: unknown, expected: unknown) => { if (actual !== expected) throw new Error(`expected ${String(expected)}, got ${String(actual)}`); };
const fail = (message: string) => { throw new Error(message); };

const calls: Array<{url: string, init: RequestInit}> = [];
const transport = async (url: string, init: RequestInit) => {
  calls.push({url, init});
  const payload = init.method === "POST"
    ? {schema: "dev.kujolang.email.api.v1", ok: true, data: {result: {message_id: "em_msg_fixture"}}}
    : {schema: "dev.kujolang.email.api.v1", ok: true, data: {result: {body_included: false}}};
  return {status: init.method === "POST" ? 202 : 200, async text() { return JSON.stringify(payload); }};
};

async function main() {
  const client = new KujoEmailClient("https://email.example.test/", "fixture-secret", transport);
  const response = await client.send({from: "Billing@Example.com", to: "Customer@Example.net", kind: "transactional", subject: "Receipt", text: "Thanks"}, "order-123");
  equal(response.ok, true);
  equal(calls[0].url, "https://email.example.test/v1/messages");
  equal((calls[0].init.headers as Record<string,string>)["Idempotency-Key"], "order-123");
  equal(JSON.parse(calls[0].init.body as string).from, "billing@example.com");
  await client.send({from:"billing@example.com",to:["to@example.net"],cc:["cc@example.org"],bcc:["bcc@example.edu"],replyTo:"help@example.com",kind:"transactional",subject:"Complete",text:"plain",html:"<p>html</p>",headers:[{name:"X-Order-ID",value:"1"}],attachments:[{filename:"receipt.txt",contentType:"text/plain",contentBase64:"cmVjZWlwdA=="}],tags:{purpose:"test"},metadata:{order:"1"},scheduledEpoch:100,ipPool:"transactional"}, "full-1");
  const completeBody = JSON.parse(calls[1].init.body as string);
  equal(completeBody.cc[0], "cc@example.org");
  equal(completeBody.bcc[0], "bcc@example.edu");
  equal(completeBody.attachments[0].content_base64, "cmVjZWlwdA==");
  equal(completeBody.ip_pool, "transactional");
  await client.trace("em_msg_fixture");
  equal(calls[2].init.method, "GET");
  for (const [action, code] of [
    [() => client.send({from:"bad",to:"b@example.net",kind:"transactional",subject:"x"}, "key"), "EMAIL_SDK_MESSAGE_INVALID"],
    [() => client.send({from:"a@example.com",to:"b@example.net",kind:"marketing",subject:"x"}, "key"), "EMAIL_POLICY_CONSENT_REQUIRED"],
    [() => client.trace("bad"), "EMAIL_SDK_MESSAGE_ID_INVALID"],
  ] as const) {
    try { await action(); fail(code); } catch (error) { equal((error as KujoEmailError).code, code); }
  }
  const bad = new KujoEmailClient("https://email.example.test", "secret", async () => ({status: 200, async text(){return "{}";}}));
  try { await bad.trace("em_msg_fixture"); fail("schema"); } catch (error) { equal((error as KujoEmailError).code, "EMAIL_SDK_RESPONSE_SCHEMA_INVALID"); }
  console.log("TypeScript SDK tests: 14 passed");
}

main();
