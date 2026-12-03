import { planLegacyImport } from './legacy-preview.mjs';
const assert = (v,m)=>{if(!v)throw Error(m)};
const a={"label":"Gennaio 2024","observed":123,"rInvest":10},b={"label":"Feb 2024","observed":-1,"rInvest":20},c={"label":"Gennaio 2024","observed":999,"rInvest":10};
const cases=[()=>{const r=planLegacyImport([{source:"A",data:{months:[a,b],initLiq:50}},{source:"B",data:{months:[{rInvest:10,observed:123,label:"Gennaio 2024"}]}}]);assert(r.ready.length===2&&r.ready[0].occurrences.length===2&&r.monthPreviewClear&&r.canCommit===false&&r.otherFields[0].fields.initLiq===50,"identical merge");},
()=>{const r=planLegacyImport([{source:"A",data:{months:[a,c]}}]);assert(r.conflicts.length===1&&r.ready.length===0&&!r.monthPreviewClear,"conflict");},
()=>{const r=planLegacyImport([{source:"A",data:{months:[{label:"Mese 1",observed:10},{label:"Marzo 2024",observed:null},{label:"Aprile 2024",observed:""}]}}]);assert(r.invalid.length===3&&!r.monthPreviewClear,"invalid rows");},
()=>{const r=planLegacyImport([{source:"A",data:{months:[{label:"2024-12",observed:0}]}}]);assert(r.ready[0].month==="2024-12","ISO");},
()=>{let blocked=false;try{planLegacyImport([{source:"A",data:{months:[]}},{source:"A",data:{months:[]}}]);}catch{blocked=true}assert(blocked,"duplicate source");}];
cases.forEach(f=>f());
console.log('PASS '+cases.length+' legacy preview tests');
