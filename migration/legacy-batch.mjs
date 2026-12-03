// First import only. Persist the exact batch locally before sending; retry same request ID.
// Primary source and every conflict selection require explicit user confirmation.
export function buildLegacyBatch(preview, choices, newId){
  const object=x=>x!==null&&typeof x==="object"&&!Array.isArray(x);
  const canonical=x=>Array.isArray(x)? "["+x.map(canonical).join(",")+"]":object(x)?"{"+Object.keys(x).sort().map(k=>JSON.stringify(k)+":"+canonical(x[k])).join(",")+"}":JSON.stringify(x);
  const numeric=(v,limit,nonnegative=false)=>{
    if(typeof v!=="number"&&!(typeof v==="string"&&/^-?\d+(?:\.\d+)?$/.test(v)))throw Error("Invalid financial number");
    const n=Number(v);
    if(!Number.isFinite(n)||Math.abs(n)>=limit||(nonnegative&&n<0))throw Error("Financial number out of bounds");
    return v;
  };
  if(!object(preview)||!Array.isArray(preview.originals)||!preview.originals.length||!object(choices)||typeof newId!=="function")throw Error("Invalid import input");
  if(preview.invalid.length)throw Error("Resolve invalid months before import");
  const source=preview.originals.find(x=>x.source===choices.primarySource);
  if(!source)throw Error("Explicit primary source required for holdings and settings");
  if(!Array.isArray(source.data.holdings)||!object(source.data.cfg)||!Array.isArray(source.data.crash))throw Error("Primary source missing holdings or rules");
  const ops=[], ids=new Set();
  const id=()=>{const v=newId();if(typeof v!=="string"||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(v)||ids.has(v))throw Error("Invalid or repeated operation ID");ids.add(v);return v;};
  const rev=(type,p)=>ops.push({type,expected_revision:0,operation_id:id(),...p});
  const months=preview.ready.map(x=>({month:x.month,row:x.row}));
  const resolution=choices.months??{};
  if(!object(resolution))throw Error("Invalid month choices");
  for(const c of preview.conflicts){
    const sel=resolution[c.month];
    if(!object(sel))throw Error("Unresolved month: "+c.month);
    const chosen=c.entries.find(x=>x.source===sel.source&&x.index===sel.index);
    if(!chosen)throw Error("Invalid month resolution: "+c.month);
    months.push({month:c.month,row:chosen.row});
  }
  for(const m of months.sort((a,b)=>a.month.localeCompare(b.month))){
    rev("month",{month:m.month+"-01",observed:numeric(m.row.observed,1e15),payload:m.row});
  }
  const seenIsin=new Set();
  for(const h of source.data.holdings){
    if(!object(h)||typeof h.name!=="string")throw Error("Invalid holding");
    const isin=String(h.isin??"").trim().toUpperCase()||null;
    if(isin&&!/^[A-Z]{2}[A-Z0-9]{9}[0-9]$/.test(isin))throw Error("Invalid ISIN");
    if(!h.manual&&isin){if(seenIsin.has(isin))throw Error("Duplicate broker holding "+isin);seenIsin.add(isin);}
    const qty=numeric(h.qty,1e18,true);
    const avg=h.buyPrice==null||h.buyPrice===""?null:numeric(h.buyPrice,1e15,true);
    rev("holding",{holding_id:id(),isin,quantity:qty,average_price:avg,payload:h});
  }
  const {months:_m,holdings:_h,scalableTransactions:_t,cfg,crash,...settings}=source.data;
  rev("rule",{rule_type:"pac",payload:{cfg}});
  rev("rule",{rule_type:"crash",payload:{crash}});
  rev("rule",{rule_type:"settings",payload:settings});
  const transactions=new Map();
  for(const e of preview.originals){
    const list=e.data.scalableTransactions??[];
    if(!Array.isArray(list))throw Error("Invalid legacy transactions");
    for(const t of list){
      if(!object(t)||typeof t.id!=="string"||!t.id.trim()||t.id.length>256)throw Error("Transaction without stable ID");
      if(transactions.has(t.id)&&canonical(transactions.get(t.id))!==canonical(t))throw Error("Conflicting transaction "+t.id);
      transactions.set(t.id,t);
    }
    ops.push({type:"legacy_archive",source:e.source,payload:e.data});
  }
  for(const [external_id,payload] of transactions)ops.push({type:"transaction",source:"scalable",external_id,occurred_at:null,payload});
  if(ops.length>2000)throw Error("Import exceeds atomic batch limit");
  return {request_id:id(),operations:ops,counts:{months:months.length,holdings:source.data.holdings.length,transactions:transactions.size,archives:preview.originals.length},primarySource:source.source};
}
