// Legacy proportional deficit allocation, rounded to exact cents.
export function rebalance(values,targets,amount){
 if(!Array.isArray(values)||!Array.isArray(targets)||values.length!==targets.length||!values.length||values.some(v=>!Number.isFinite(v)||v<0)||targets.some(t=>!Number.isFinite(t)||t<0||t>100)||!Number.isFinite(amount)||amount<0||amount>1e12)throw Error('Invalid allocation');
 const total=values.reduce((a,b)=>a+b,0),targetSum=targets.reduce((a,b)=>a+b,0);
 const current=values.map(v=>total>0?v/total*100:0);
 if(Math.abs(targetSum-100)>0.00005)return {current,targetSum,invest:null};
 const cents=Math.round(amount*100),budget=cents/100;
 const gaps=values.map((v,i)=>Math.max(0,targets[i]/100*(total+budget)-v)),gapSum=gaps.reduce((a,b)=>a+b,0);
 const raw=targets.map((t,i)=>cents*(gapSum>0?gaps[i]/gapSum:t/targetSum)),base=raw.map(Math.floor);
 const left=cents-base.reduce((a,b)=>a+b,0),order=raw.map((v,i)=>({i,f:v-base[i]})).sort((a,b)=>b.f-a.f||a.i-b.i);
 for(let j=0;j<left;j++)base[order[j%order.length].i]++;
 return {current,targetSum,invest:base.map(n=>n/100)};
}
