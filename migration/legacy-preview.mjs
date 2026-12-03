// Pure legacy month import preview; no network, persistence or financial mutation.
// All non-month fields and original documents are retained for subsequent reconciliation.
export function planLegacyImport(sources) {
  if (!Array.isArray(sources) || !sources.length) throw Error("At least one source required");
  const names=["gen","feb","mar","apr","mag","giu","lug","ago","set","ott","nov","dic"];
  const full=["gennaio","febbraio","marzo","aprile","maggio","giugno","luglio","agosto","settembre","ottobre","novembre","dicembre"];
  const canonical=(label)=>{
    if(typeof label!=="string") return null;
    const s=label.trim().toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g,"").replace(/\./g,"");
    let m=s.match(/^(\d{4})-(0[1-9]|1[0-2])$/);
    if(m&&Number(m[1])>=1900&&Number(m[1])<=2199)return m[1]+"-"+m[2];
    m=s.match(/^([a-z]+)\s+(\d{4})$/);
    if(!m||Number(m[2])<1900||Number(m[2])>2199)return null;
    let i=names.indexOf(m[1]); if(i<0)i=full.indexOf(m[1]);
    return i<0?null:m[2]+"-"+String(i+1).padStart(2,"0");
  };
  const stable=(x)=>Array.isArray(x)? "["+x.map(stable).join(",")+"]": x!==null&&typeof x==="object"?"{"+Object.keys(x).sort().map(k=>JSON.stringify(k)+":"+stable(x[k])).join(",")+"}":JSON.stringify(x);
  const object=x=>x!==null&&typeof x==="object"&&!Array.isArray(x);
  const byMonth=new Map(), invalid=[], counts=[], originals=[], otherFields=[];
  const seenSources=new Set();
  for(const entry of sources){
    if(!object(entry)||typeof entry.source!=="string"||!entry.source.trim()||seenSources.has(entry.source)||!object(entry.data)||!Array.isArray(entry.data.months))throw Error("Invalid or duplicate legacy source");
    seenSources.add(entry.source);
    const data=entry.data, source=entry.source;
    originals.push({source,data});
    const {months,...rest}=data;
    otherFields.push({source,fields:rest});
    counts.push({source,months:months.length,holdings:Array.isArray(data.holdings)?data.holdings.length:null,transactions:Array.isArray(data.scalableTransactions)?data.scalableTransactions.length:null});
    months.forEach((row,index)=>{
      const key=object(row)?canonical(row.label):null;
      const observed=object(row)?row.observed:null;
      const numeric=typeof observed==="number"?Number.isFinite(observed):typeof observed==="string"&&/^-?\d+(?:\.\d+)?$/.test(observed)&&Number.isFinite(Number(observed));
      if(!key||!numeric||Math.abs(Number(observed))>=1e15){invalid.push({source,index,row,reason:"Unrecognized month or invalid observed value"});return;}
      const group=byMonth.get(key)||[];
      group.push({source,index,row});byMonth.set(key,group);
    });
  }
  const ready=[],conflicts=[];
  for(const [month,entries] of [...byMonth].sort((a,b)=>a[0].localeCompare(b[0]))){
    const same=entries.every(e=>stable(e.row)===stable(entries[0].row));
    if(same)ready.push({month,row:entries[0].row,occurrences:entries.map(({source,index})=>({source,index}))});
    else conflicts.push({month,entries});
  }
  return {counts,ready,conflicts,invalid,originals,otherFields,monthPreviewClear:!conflicts.length&&!invalid.length,canCommit:false};
}
