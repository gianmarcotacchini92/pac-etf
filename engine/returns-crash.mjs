// Approximate legacy performance: monthly observations, mid-month contributions.
export function legacyReturns(timeline,initial,monthKeys){
 const rows=timeline.rows,n=rows.length;
 if(!Number.isFinite(initial)||initial<0||!n||monthKeys.length!==n)return null;
 const ordinal=s=>{if(typeof s!=='string'||!/^\d{4}-(0[1-9]|1[0-2])-01$/.test(s))return NaN;return Number(s.slice(0,4))*12+Number(s.slice(5,7));};
 const ord=monthKeys.map(ordinal);if(ord.some((x,i)=>!Number.isFinite(x)||(i>0&&x!==ord[i-1]+1)))return null;
 let prev=initial,product=1,count=0,valid=true;
 // Like the original app, skip initial months with no capital, then chain returns.
 // A later non-positive base interrupts the chain rather than inventing a return.
 for(const r of rows){if(!Number.isFinite(r.perf)||!Number.isFinite(r.patr)){valid=false;break;}if(prev===0&&count===0){prev=r.patr;continue;}if(prev<=0||1+r.perf/prev<0){valid=false;break;}product*=1+r.perf/prev;prev=r.patr;count++;}
 const twr=valid&&count>0&&Number.isFinite(product)?product-1:null;
 const annual=twr===null?null:Math.pow(1+twr,12/n)-1;
 const flows=[{t:0,cf:-initial},...rows.map((r,i)=>({t:(i+.5)/12,cf:-r.deposit})),{t:n/12,cf:rows[n-1].patr}].filter(x=>x.cf!==0);
 // Refuse ambiguous cashflow signs (withdrawals may produce multiple roots).
 const changes=flows.reduce((a,x,i)=>a+(i>0&&Math.sign(x.cf)!==Math.sign(flows[i-1].cf)?1:0),0);
 let xirr=null;
 if(changes===1&&flows[0]?.cf<0&&flows.at(-1)?.cf>0){
  const npv=r=>flows.reduce((s,x)=>s+x.cf/Math.pow(1+r,x.t),0);
  let lo=-.9999,hi=10,fl=npv(lo),fh=npv(hi);
  if(Number.isFinite(fl)&&Number.isFinite(fh)&&fl*fh<=0){for(let i=0;i<180;i++){const m=(lo+hi)/2,f=npv(m);if(!Number.isFinite(f))break;if(Math.abs(f)<1e-7||hi-lo<1e-12){xirr=m;break;}if(fl*f<=0)hi=m;else{lo=m;fl=f;}}}
 }
 return {twr,twrAnnual:Number.isFinite(annual)?annual:null,xirr,months:n,twrPeriods:count,approximate:true};
}
// Compare broker holdings-only valuation to historic holdings-only values.
// Never use cash-inclusive totals or an incomplete quote set for this calculation.
export function marketCorrection(timeline,initialPortfolio,current,levels){
 if(!timeline||!Number.isFinite(initialPortfolio)||initialPortfolio<0||!Number.isFinite(current)||current<0||!Array.isArray(levels)||!levels.length)throw Error('Missing comparable portfolio data');
 const peak=Math.max(initialPortfolio,current,...timeline.rows.flatMap(r=>[r.observed,r.endVal]));
 if(!(peak>0)||!Number.isFinite(peak)||!Number.isFinite(timeline.liq))throw Error('Invalid peak or reserve');
 const reserve=Math.max(0,timeline.liq),dd=(current-peak)/peak*100;let sum=0;
 const seen=new Set(),rows=levels.map(l=>{const d=Number(l.dd),p=Number(l.pct);if(l.dd===''||l.pct===''||l.dd==null||l.pct==null||!Number.isFinite(d)||d>=0||d< -100||!Number.isFinite(p)||p<0||p>100||seen.has(d))throw Error('Invalid or duplicate correction rule');seen.add(d);sum+=p;return {dd:d,pct:p,threshold:peak*(1+d/100),hit:current<=peak*(1+d/100),amount:reserve*p/100};}).sort((a,b)=>b.dd-a.dd);
 const hitAmount=rows.filter(x=>x.hit).reduce((a,r)=>a+r.amount,0);
 return {peak,current,dd,reserve,rows,percentSum:sum,allocationValid:Math.abs(sum-100)<.01,hitAmount:Math.min(reserve,hitAmount),indicative:true};
}
