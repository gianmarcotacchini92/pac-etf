import assert from 'node:assert/strict';
import {legacyReturns,marketCorrection} from './returns-crash.mjs';
const a={rows:[{perf:100,deposit:0,patr:1100,observed:1100,endVal:1100}],liq:100};
const r=legacyReturns(a,1000,['2026-01-01']);assert.ok(Math.abs(r.twr-.1)<1e-9);assert.ok(Math.abs(r.xirr-(1.1**12-1))<1e-7);
assert.equal(legacyReturns({rows:[...a.rows,...a.rows]},1000,['2026-01-01','2026-03-01']),null);
const c=marketCorrection(a,1000,880,[{dd:-10,pct:40},{dd:-20,pct:60}]);assert.equal(c.peak,1100);assert.equal(c.dd,-20);assert.equal(c.hitAmount,100);assert.equal(c.allocationValid,true);
assert.equal(marketCorrection(a,1000,990,[{dd:-10,pct:25},{dd:-20,pct:50}]).allocationValid,false);
assert.throws(()=>marketCorrection(a,1000,880,[{dd:-10,pct:40},{dd:-10,pct:60}]));
console.log('PASS: returns, gaps, correction thresholds and reserve cap');

const zeroStart={rows:[{perf:0,deposit:1000,patr:1000},{perf:100,deposit:0,patr:1100}]};
const z=legacyReturns(zeroStart,0,['2026-01-01','2026-02-01']);
assert.ok(Math.abs(z.twr-.1)<1e-9);
assert.ok(Math.abs(z.twrAnnual-(1.1**6-1))<1e-9);
assert.equal(z.twrPeriods,1);
assert.equal(legacyReturns({rows:[{perf:0,deposit:1000,patr:1000}]},0,['2026-01-01']).twr,null);
assert.equal(legacyReturns({rows:[{perf:-1000,deposit:0,patr:0},{perf:0,deposit:1000,patr:1000}]},1000,['2026-01-01','2026-02-01']).twr,null);
console.log('PASS: zero initial capital, legacy annualization and undefined return bases');
