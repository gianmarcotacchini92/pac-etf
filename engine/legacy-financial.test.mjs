import assert from 'node:assert/strict';
import {deriveLegacyTimeline,projectLegacyGoal,previewMonthlyPac,projectGoalSeries} from './legacy-financial.mjs';
const fixture={initValue:1000,initLiq:100,cfg:{budget:200,target:200,minInvest:100},months:[{label:'Jan',observed:1250,real:true,rInvest:100,rToLiq:100,rFromLiq:0,rDeposit:200},{label:'Feb',observed:1100,real:true,rInvest:250,rToLiq:0,rFromLiq:50,rDeposit:200}]};
const out=deriveLegacyTimeline(fixture);
assert.equal(out.rows[0].patr,1550);assert.equal(out.rows[0].perf,250);
assert.equal(out.rows[1].patr,1500);assert.equal(out.rows[1].perf,-250);
assert.equal(out.contributed,1500);assert.equal(out.profit,0);assert.equal(out.estimated,false);
const p=deriveLegacyTimeline({initValue:1000,initLiq:100,cfg:fixture.cfg,months:[{observed:1250},{observed:1100}]});
assert.equal(p.rows[0].invest,100);assert.equal(p.rows[0].toLiq,100);assert.equal(p.rows[1].fromLiq,200);assert.equal(p.rows[1].shortfall,50);assert.equal(p.estimated,true);
assert.equal(projectLegacyGoal(1000,100,0,1200),2);assert.equal(projectLegacyGoal(1000,0,0,1200),null);
assert.throws(()=>deriveLegacyTimeline({...fixture,cfg:{...fixture.cfg,minInvest:201}}));
console.log('PASS: real cashflows, legacy suggestions, projection, invalid rules');

const cfg=fixture.cfg;
for(const [observed,previous,reserve] of [[1250,1000,100],[1050,1000,100],[900,1000,100],[700,1000,50],[1000,1000,0]]){
 const q=previewMonthlyPac(observed,previous,reserve,cfg),row=deriveLegacyTimeline({cfg,initValue:previous,initLiq:reserve,months:[{observed}]}).rows[0];
 for(const k of ['invest','toLiq','fromLiq','shortfall','deposit'])assert.equal(q[k],row[k]);
 assert.equal(q.endValue,row.endVal);assert.equal(q.reserveAfter,row.liq);
}
assert.throws(()=>previewMonthlyPac(100,100,10,{...cfg,minInvest:201}));
assert.throws(()=>previewMonthlyPac(-1,100,10,cfg));
const points=projectGoalSeries(1000,100,0,1200);assert.equal(points[0].value,1000);assert.equal(points[0].goal,1200);assert(points.every(p=>p.value===1000+100*p.month&&p.contributed===p.value));
assert.equal(projectGoalSeries(1000,0,0,1200).at(-1).month,600);
console.log('PASS: PAC preview matches legacy branches; goal series, bounded horizon');
