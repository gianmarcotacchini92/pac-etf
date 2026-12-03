import assert from 'node:assert/strict';
import {rebalance} from './rebalance.mjs';
assert.deepEqual(rebalance([80,20],[60,40],20).invest,[0,20]);
assert.deepEqual(rebalance([60,40],[60,40],100).invest,[60,40]);
assert.deepEqual(rebalance([0,0,0],[33.3333,33.3333,33.3334],1).invest,[.33,.33,.34]);
assert.equal(rebalance([80,20],[40,40],20).invest,null);
assert.deepEqual(rebalance([80,20],[60,40],0).invest,[0,0]);
for(let n=1;n<100;n++){const q=rebalance([1,3,7],[20,30,50],n/100);assert.equal(q.invest.reduce((s,v)=>s+Math.round(v*100),0),n);assert(q.invest.every(v=>v>=0));}
assert.throws(()=>rebalance([1,2],[-1,101],10));
assert.throws(()=>rebalance([1,NaN],[50,50],10));
console.log('PASS: buy-only allocation, target sum guard, exact cent conservation');
