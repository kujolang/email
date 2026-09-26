const http = require("node:http");
const assert = require("node:assert/strict");
const {KujoEmailClient} = require(process.argv[2]);

async function main() {
  let sinkRequests = 0;
  let scenario = 302;
  let utf8Bytes;
  const sink = http.createServer((req, res) => {
    sinkRequests++;
    req.resume();
    res.end(JSON.stringify({schema: "dev.kujolang.email.api.v1", ok: true, data: {result: {}}}));
  });
  await new Promise(resolve => sink.listen(0, "127.0.0.1", resolve));
  const origin = http.createServer((req, res) => {
    req.resume();
    if (scenario === "utf8") {
      res.writeHead(200, {"Content-Type": "application/json"});
      res.write(Buffer.from('{"schema":"dev.kujolang.email.api.v1","ok":true,"data":{"value":"'));
      for (const octet of utf8Bytes) res.write(Buffer.from([octet]));
      res.end('"}}');
      return;
    }
    if (scenario === "oversize") {
      // No EOF: the client must reject during intake, not after response.text().
      res.writeHead(200, {"Content-Type": "application/json"});
      res.write(Buffer.alloc(9 * 1024 * 1024, 32));
      return;
    }
    res.writeHead(scenario, {Location: `http://127.0.0.1:${sink.address().port}/sink`});
    res.end();
  });
  await new Promise(resolve => origin.listen(0, "127.0.0.1", resolve));
  try {
    const client = new KujoEmailClient(`http://127.0.0.1:${origin.address().port}`, "fixture-only-credential");
    for (scenario of [301, 302, 303, 307, 308]) {
      await assert.rejects(client.trace("em_msg_fixture"), error => error.code === "EMAIL_SDK_REDIRECT_DENIED");
      assert.equal(sinkRequests, 0);
    }
    scenario = 307;
    await assert.rejects(client.send({from: "a@example.com", to: "b@example.net", kind: "transactional", subject: "Fixture", text: "private fixture body"}, "redirect-fixture"), error => error.code === "EMAIL_SDK_REDIRECT_DENIED");
    assert.equal(sinkRequests, 0);
    scenario = "oversize";
    let timer;
    try {
      await Promise.race([
        assert.rejects(client.trace("em_msg_fixture"), error => error.code === "EMAIL_SDK_RESPONSE_TOO_LARGE"),
        new Promise((_, reject) => { timer = setTimeout(() => reject(new Error("response was not bounded before EOF")), 5000); }),
      ]);
    } finally { clearTimeout(timer); }
    scenario = "utf8";
    utf8Bytes = Buffer.from("é🙂");
    assert.equal((await client.trace("em_msg_fixture")).data.value, "é🙂");
    for (utf8Bytes of [Buffer.from([255]), Buffer.from([192,175]), Buffer.from([226,130])]) {
      await assert.rejects(client.trace("em_msg_fixture"), error => error.code === "EMAIL_SDK_RESPONSE_INVALID" && error.status === 200);
    }
    for (const url of ["http://localhost:80@outside.invalid", "https://user:password@example.test", "http://outside.invalid", "https://example.test/#fragment", "https://example.test/?query", "https://example.test/\n", "http://localhost:bad"]) {
      assert.throws(() => new KujoEmailClient(url, "fixture-only-credential"), error => error.code === "EMAIL_SDK_CLIENT_INVALID");
    }
    console.log(JSON.stringify({typescript_redirect_cases: 6, url_negatives: 7, utf8_cases: 4, streaming_limit_before_eof: true, redirect_requests: sinkRequests, passed: true}));
  } finally {
    for (const server of [origin, sink]) { server.closeAllConnections(); await new Promise(resolve => server.close(resolve)); }
  }
}
main().catch(error => { console.error(error.message); process.exitCode = 1; });
