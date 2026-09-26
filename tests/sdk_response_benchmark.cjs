const {performance} = require('node:perf_hooks');
const {createHash} = require('node:crypto');
const modules = process.argv.slice(2).map(path => require(path));
const NativeEncoder = global.TextEncoder;
let encodedBytes = 0;
global.TextEncoder = class extends NativeEncoder {
  encode(input) { const out = super.encode(input); encodedBytes += out.byteLength; return out; }
};
const wire = Buffer.from(JSON.stringify({schema:'dev.kujolang.email.api.v1',ok:true,data:{value:'é'.repeat(3*1024*1024)}}));
global.fetch = async () => new Response(wire, {status:200});
async function run(module, label) {
  const client = new module.KujoEmailClient('https://fixture.invalid','fixture');
  for (let i=0;i<3;i++) await client.trace('em_msg_fixture');
  global.gc?.(); encodedBytes=0;
  const times=[]; let result;
  for (let i=0;i<20;i++) { const start=performance.now(); result=await client.trace('em_msg_fixture'); times.push(performance.now()-start); }
  times.sort((a,b)=>a-b);
  return {label,samples:times.length,wire_bytes:wire.length,median_ms:times[10],p95_ms:times[18],encoded_bytes:encodedBytes,result_hash:createHash('sha256').update(JSON.stringify(result)).digest('hex')};
}
(async()=>{
  const results=[];
  for(let round=0;round<3;round++) {
    const order=round%2 ? [1,0] : [0,1];
    for(const i of order) results.push(await run(modules[i],i===0?'before':'after'));
  }
  if(new Set(results.map(x=>x.result_hash)).size!==1) throw Error('result drift');
  console.log(JSON.stringify({scope:'synthetic bounded large SDK response; not mail throughput',node:process.version,results},null,2));
})().catch(e=>{console.error(e);process.exitCode=1;});
