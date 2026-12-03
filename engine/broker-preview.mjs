// Convert a broker snapshot into a non-destructive reconciliation preview.
// No transport or writes; the caller must identify the account and approve changes.
export function planBrokerSnapshot(snapshot,holdings,quotes){
 const validIsin=x=>typeof x==='string'&&/^[A-Z]{2}[A-Z0-9]{9}[0-9]$/.test(x);
 const timestamp=x=>typeof x==='string'&&/T/.test(x)&&/(Z|[+-]\d\d:\d\d)$/.test(x)&&Number.isFinite(Date.parse(x));
 const finite=(x,min=0)=>typeof x==='number'&&Number.isFinite(x)&&x>=min;
 if(!snapshot||!timestamp(snapshot.asOf)||!finite(snapshot.total)||!Array.isArray(snapshot.positions)||!Array.isArray(snapshot.prices)||!Array.isArray(holdings)||!Array.isArray(quotes))throw Error('Invalid snapshot');
 const byIsin=new Map(),prices=new Map(),changes=[],missing=[],operations=[];
 for(const p of snapshot.positions){if(!validIsin(p.isin)||!finite(p.qty)||byIsin.has(p.isin)||typeof p.name!=='string')throw Error('Invalid or duplicate broker position');byIsin.set(p.isin,p);}
 for(const q of snapshot.prices){if(!validIsin(q.isin)||q.currency!=='EUR'||!finite(q.price)||q.price===0||!timestamp(q.timestampUtc)||prices.has(q.isin))throw Error('Invalid or duplicate broker quote');if(!byIsin.has(q.isin)||Date.parse(q.timestampUtc)>Date.parse(snapshot.asOf))throw Error('Inconsistent broker quote');prices.set(q.isin,q);}
 if([...byIsin.values()].some(p=>p.qty>0&&!prices.has(p.isin)))throw Error('Incomplete broker prices');
 const known=new Map();
 for(const h of holdings){if(h.archived||h.payload?.manual||!h.isin)continue;if(known.has(h.isin))throw Error('Duplicate local broker position');known.set(h.isin,h);}
 for(const p of byIsin.values()){const h=known.get(p.isin);if(!h||Number(h.quantity)!==p.qty)changes.push({isin:p.isin,name:p.name,previous:h?Number(h.quantity):null,next:p.qty,holding_id:h?.holding_id??null,revision:h?.revision??0});}
 for(const h of known.values())if(!byIsin.has(h.isin))missing.push({isin:h.isin,quantity:h.quantity,holding_id:h.holding_id,revision:h.revision});
 for(const q of prices.values()){const old=quotes.find(x=>x.isin===q.isin&&x.currency===q.currency);if(old&&Date.parse(old.quoted_at)>Date.parse(q.timestampUtc))throw Error('Older broker snapshot');if(old&&Date.parse(old.quoted_at)===Date.parse(q.timestampUtc)&&Number(old.price)!==q.price)throw Error('Conflicting quote at same timestamp');operations.push({type:'quote',isin:q.isin,currency:q.currency,quoted_at:q.timestampUtc,price:q.price});}
 operations.push({type:'snapshot',source:'scalable',snapshot_at:snapshot.asOf,total_eur:snapshot.total,payload:{positions:snapshot.positions,price_count:prices.size}});
 return {changes,missing,operations,canAutoApply:false,manualPreserved:holdings.filter(h=>h.payload?.manual&&!h.archived).length};
}
