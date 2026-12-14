// UsagePageQuery on gemini.google.com/usage. No cookies or identifiers leave WebKit.
if (location.origin !== "https://gemini.google.com") return "";
const url = new URL("/_/BardChatUi/graphql/schemas/GEMINI_WEB_GRAPHQL/executeQuery",location.origin);
url.searchParams.set("query_signature","2/5lDNmBrHIZkSoin7wYb4bP/STTnKMgWgTsrorauoKeg=");
url.searchParams.set("variables", JSON.stringify({
  g1Request:{entrypoints:["GEMINI_USAGE_SETTINGS_UPGRADE_BANNER"]},
  workspaceRequest:{recommendationsForSurfaceRequests:[]}, includeUsageLimits:true
}));
const response = await fetch(url,{mode:"same-origin",cache:"no-store",redirect:"error"});
if (!response.ok) return "";
const body = (await response.text()).replace(/^\)\]\}'\s*/, "");
let results;
try { results = [JSON.parse(body)].flat(); }
catch { results = body.split("\n").flatMap(line=>{try{return [JSON.parse(line)].flat()}catch{return []}}); }
for (const part of results) {
  const viewer = part?.data?.viewer;
  const pools = viewer?.if_can_see_usage_limits?.rpcs?.getUsageInfo?.pools ?? viewer?.rpcs?.getUsageInfo?.pools;
  if (!Array.isArray(pools)) continue;
  return JSON.stringify(["GXU_FIVE_HOURLY","GXU_WEEKLY"].map(kind=>{
    const p=pools.find(x=>x?.poolType===kind);
    const used=p?.percentageUsed;
    const reset=Date.parse(p?.gxu?.windowRefreshesAt);
    return {pct:Number.isFinite(used)&&used>=0?Math.max(0,100-100*used):null,
            reset:Number.isFinite(reset)?reset/1000:null};
  }));
}
return "";
