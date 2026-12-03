// Legacy-equivalent calculations on valid inputs; never mutates archived records.
// Non-recorded months are explicitly estimates and must not be persisted as real values.
export function deriveLegacyTimeline(state){
  const read=(v,label,allowEmpty=false)=>{if(allowEmpty&&(v===undefined||v===null||v===''))return 0;if(typeof v!=='number'&&!(typeof v==='string'&&/^-?\d+(?:\.\d+)?$/.test(v.trim())))throw Error('Invalid '+label);const n=Number(v);if(!Number.isFinite(n))throw Error('Invalid '+label);return n};
  const cfg=state.cfg;if(!cfg||!Array.isArray(state.months))throw Error('Missing PAC configuration or history');
  const budget=read(cfg.budget,'budget'),target=read(cfg.target,'target'),minInvest=read(cfg.minInvest,'minimum');
  if(budget<0||target<0||minInvest<0||minInvest>budget)throw Error('Invalid PAC rules');
  const initial=read(state.initValue,'initial value'),initialCash=read(state.initLiq,'initial cash');if(initial<0||initialCash<0)throw Error('Invalid initial capital');
  let prevEnd=initial,liq=initialCash,totalInvested=0,contributed=initial+initialCash,prevPatr=contributed;
  const rows=[];
  for(const [i,m] of state.months.entries()){
    if(!m||typeof m!=='object')throw Error('Invalid month');
    const observed=read(m.observed,'observed value'),marketDelta=observed-prevEnd,needed=target-marketDelta;
    let invest,toLiq=0,fromLiq=0,shortfall=0;
    if(m.real===true){invest=read(m.rInvest,'real invested',true);toLiq=read(m.rToLiq,'real to cash',true);fromLiq=read(m.rFromLiq,'real from cash',true);}
    else if(needed<=minInvest){invest=minInvest;toLiq=budget-minInvest;}
    else if(needed<=budget){invest=needed;toLiq=budget-needed;}
    else{fromLiq=Math.min(needed-budget,Math.max(0,liq));invest=budget+fromLiq;shortfall=needed-budget-fromLiq;}
    const endVal=observed+invest,newLiq=liq+toLiq-fromLiq;
    const deposit=m.real===true&&m.rDeposit!==undefined&&m.rDeposit!==null&&m.rDeposit!==''?read(m.rDeposit,'real deposit'):invest+toLiq-fromLiq;
    const patr=endVal+newLiq,perf=patr-prevPatr-deposit;
    contributed+=deposit;totalInvested+=invest;liq=newLiq;
    if(![endVal,liq,patr,perf,contributed,totalInvested].every(Number.isFinite))throw Error('Invalid derived values');
    rows.push({label:m.label||'Mese '+(i+1),observed,perf,invest,toLiq,fromLiq,shortfall,liq,endVal,patr,deposit,contributed,kind:m.real===true?'recorded':'legacy_estimate'});
    prevEnd=endVal;prevPatr=patr;
  }
  return {rows,liq,prevEnd,totalInvested,contributed,profit:prevPatr-contributed,estimated:rows.some(r=>r.kind==='legacy_estimate')};
}
export function projectLegacyGoal(start,monthly,annualRatePct,goal){
 if(![start,monthly,annualRatePct,goal].every(Number.isFinite)||start<0||monthly<0||goal<=0||annualRatePct<=-100)throw Error('Invalid projection parameters');
 if(goal<=start)return 0;
 const rate=annualRatePct/100/12;let value=start;
 for(let m=1;m<=1200;m++){value=value*(1+rate)+monthly;if(!Number.isFinite(value))throw Error('Projection overflow');if(value>=goal)return m;}
 return null;
}

 // Preview a new month using precisely the legacy rule, never rewrite an existing month.
export function previewMonthlyPac(observed,previousEtf,reserve,cfg){
 if(![observed,previousEtf,reserve].every(Number.isFinite)||observed<0||previousEtf<0)throw Error('Valori PAC non validi');
 const valid=v=>v!==null&&v!==undefined&&v!==''&&Number.isFinite(Number(v));
 if(!cfg||![cfg.budget,cfg.target,cfg.minInvest].every(valid))throw Error('Regole PAC mancanti');
 const budget=Number(cfg.budget),target=Number(cfg.target),min=Number(cfg.minInvest);
 if(budget<0||target<0||min<0||min>budget)throw Error('Regole PAC non valide');
 const performance=observed-previousEtf,needed=target-performance;
 const round=n=>Math.round((n+Number.EPSILON)*100)/100;
 const invest=round(needed<=min?min:needed<=budget?needed:budget+Math.min(needed-budget,Math.max(0,reserve)));
 const fromLiq=round(Math.max(0,invest-budget)),toLiq=round(Math.max(0,budget-invest));
 return {performance,invest,toLiq,fromLiq,deposit:round(invest+toLiq-fromLiq),shortfall:Math.max(0,needed-invest),reserveAfter:reserve+toLiq-fromLiq,endValue:observed+invest};
}
export function projectGoalSeries(start,monthly,annualRatePct,goal){
 const horizon=projectLegacyGoal(start,monthly,annualRatePct,goal);
 const limit=Math.min(600,Math.max(12,Math.ceil((horizon??600)*1.15))),step=Math.max(1,Math.ceil(limit/90));
 const rate=annualRatePct/1200;let value=start;const points=[];
 for(let m=0;m<=limit;m++){if(!Number.isFinite(value))throw Error('Projection overflow');if(m%step===0||m===limit)points.push({month:m,value,contributed:start+monthly*m,goal});value=value*(1+rate)+monthly;}
 return points;
}
