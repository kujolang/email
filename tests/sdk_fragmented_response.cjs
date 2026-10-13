// Exercise default response intake under a fixed V8 heap, not wall-time targets.
// Tiny fragments must not turn a 1 MiB JSON body into an unbounded object list.
const assert = require("node:assert/strict");
const {spawnSync} = require("node:child_process");
const path = require("node:path");

if (process.argv[3] !== "--worker") {
  const result = spawnSync(process.execPath, ["--max-old-space-size=96", __filename,
    path.resolve(process.argv[2]), "--worker"], {encoding:"utf8", timeout:20000, maxBuffer:1024*1024});
  if (result.status !== 0 || result.error) {
    process.stderr.write(result.stderr || "");
    throw result.error || new Error("Fragmented SDK response exceeded its heap budget or failed validation");
  }
  process.stdout.write(result.stdout);
} else {
  const {KujoEmailClient} = require(process.argv[2]);
  const count = 1024 * 1024;
  let read = 0;
  global.fetch = async () => ({status:200,body:{getReader:() => ({
    async read() {
      read++;
      if (read === 1) return {done:false,value:Buffer.from('{"schema":"dev.kujolang.email.api.v1","ok":true,"data":{"value":"')};
      if (read <= count + 1) return {done:false,value:new Uint8Array([97])};
      if (read === count + 2) return {done:false,value:Buffer.from('"}}')};
      return {done:true};
    },
    async cancel() { throw new Error("Valid bounded stream was cancelled"); },
  })}});
  (async () => {
    const result = await new KujoEmailClient("https://example.test","synthetic-fixture").trace("em_msg_fixture");
    assert.equal(result.data.value, "a".repeat(count));
    assert.equal(read, count + 3);
    console.log(JSON.stringify({passed:true,one_byte_fragments:count,heap_limit_mib:96,external_requests:0}));
  })().catch(error => {console.error(error);process.exitCode=1;});
}
