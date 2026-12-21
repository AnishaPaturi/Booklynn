// Node 24. Pipe the test-only DearLifeContractTest fixture to stdin.
// The receiver uses its real verifier and schema, with an in-memory RPC stub.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
const {handler}=await import(pathToFileURL(process.argv[2]).href);
const sample=JSON.parse(readFileSync(0,'utf8'));
const seen=[];
const verify=handler({
  origins:[],secrets:{fixture:sample.secret},user:async()=>{throw Error('unexpected auth')},
  rpc:async(op,p)=>{
    if(op==='guard')return {};
    assert.equal(op,'event');
    seen.push(p);
    return {state:'processed'};
  }
});
const invoke=body=>verify(new Request('https://localhost/functions/v1/booklynn/v1/events',{
  method:'POST',body,headers:{'Content-Type':'application/json','X-BL-Key':'fixture',
    'X-BL-Nonce':sample.nonce,'X-BL-Timestamp':sample.timestamp,'X-BL-Signature':sample.signature}
}));
const body=Buffer.from(sample.body,'base64');
assert.equal((await invoke(Buffer.concat([body,Buffer.from(' ')]))).status,401);
const response=await invoke(body);
assert.equal(response.status,200);
assert.deepEqual((await response.json()).results.map(x=>x.status),[200,200,200]);
assert.deepEqual(seen.map(x=>x.data.activeSeconds),[2100,1200,1200]);
assert.deepEqual(seen.map(x=>x.kind),['reading','listening','reading']);
assert.equal(seen[0].recordId,seen[2].recordId);
assert.equal(seen[2].revision,2);
assert.equal(seen[0].data.title,'Café');
console.log('Java sender and Dear, Life verifier agree on signatures, permissions and three event payloads.');
