import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const AsyncFunction = (async()=>{}).constructor;
const query = new AsyncFunction("location","fetch",readFileSync(new URL("../usage.js",import.meta.url),"utf8"));
const fetchUsage = async pools => JSON.parse(await query({origin:"https://gemini.google.com"},async url=>{
 assert.equal(url.origin,"https://gemini.google.com");
 return {ok:true,text:async()=>JSON.stringify([{data:{viewer:{if_can_see_usage_limits:{rpcs:{getUsageInfo:{pools}}}}}}])};
}));
const rows=await fetchUsage([{poolType:"GXU_WEEKLY",percentageUsed:1},{poolType:"GXU_FIVE_HOURLY",percentageUsed:0.25,gxu:{windowRefreshesAt:"2026-12-14T00:00:00Z"}}]);
assert.equal(rows[0].pct,75);
assert.equal(rows[0].reset,Date.UTC(2026,11,14)/1000);
assert.equal(rows[1].pct,0);
assert.deepEqual((await fetchUsage([{poolType:"GXU_WEEKLY",percentageUsed:0}])).map(r=>r.pct),[null,100]);
assert.equal(await query({origin:"https://accounts.google.com"},()=>assert.fail()),"");
console.log("Web usage fixture tests passed");
