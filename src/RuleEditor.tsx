import React,{useState,useRef,useEffect} from 'react';
import {View,Text,TextInput,Pressable} from 'react-native';
import * as Crypto from 'expo-crypto';
import {client} from './client';
import type {ReadModel} from './read-model';
type Theme={bg:string;panel:string;ink:string;muted:string;line:string;accent:string;accentInk:string;warn:string};
type Kind='pac'|'crash'|'settings';
type Request={p_request_id:string;p_operation_id:string;p_rule:Kind;p_expected:number;p_patch:Record<string,unknown>};
const value=(x:unknown)=>x==null?'':String(x);
const number=(s:string)=>{const a=s.trim().replace(',','.');if(!/^-?\d+(\.\d+)?$/.test(a)||!Number.isFinite(Number(a)))throw Error('Numero non valido');return Number(a);};
export default function RuleEditor({rules,c,onSaved}:{rules:ReadModel['rules'];c:Theme;onSaved:()=>Promise<void>}){
 const [kind,setKind]=useState<Kind|null>(null),[expected,setExpected]=useState(0),[fields,setFields]=useState<string[]>([]),[levels,setLevels]=useState<{dd:string;pct:string}[]>([]),[busy,setBusy]=useState(false),[pending,setPending]=useState(false),[message,setMessage]=useState('');
 const retry=useRef<Request|null>(null),live=useRef(true);
 useEffect(()=>{live.current=true;return()=>{live.current=false;};},[]);
 const rule=(k:Kind)=>rules.find(r=>r.rule_type===k);
 function prepare(k:Kind){const r=rule(k);if(!r)return;setKind(k);setExpected(r.revision);setMessage('');retry.current=null;setPending(false);
 if(k==='pac'){const v=r.payload.cfg as Record<string,unknown>|undefined;setFields([value(v?.budget),value(v?.target),value(v?.minInvest)]);}
 else if(k==='settings'){setFields([value(r.payload.goal),value(r.payload.projMonthly),value(r.payload.projRate)]);}
 else{const a=r.payload.crash;setLevels(Array.isArray(a)?a.map(v=>({dd:value(v?.dd),pct:value(v?.pct)})):[]);}
 }
 async function run(fn:()=>Promise<void>){if(busy)return;setBusy(true);setMessage('');try{await fn();}catch(e){if(live.current){const m=e instanceof Error?e.message:typeof e==='object'&&e&&'message' in e?String(e.message):String(e);setMessage(m.includes('PAC_HISTORIC_ESTIMATES')?'Prima riconcilia i mesi storici stimati con i valori effettivi: cambiare le regole ricalcolerebbe il passato.':m.includes('PAC_RESERVE_PERCENT_SUM')?'Le percentuali della riserva devono sommare a 100%.':m);}}finally{if(live.current)setBusy(false);}}
 async function save(){if(!kind)throw Error('Seleziona le impostazioni');if(!retry.current){let patch:Record<string,unknown>;
 if(kind==='pac'){const [budget,target,minInvest]=fields.map(number);if(budget<0||target<0||minInvest<0||minInvest>budget)throw Error('Verifica budget, obiettivo e minimo');patch={budget,target,minInvest};}
 else if(kind==='settings'){const [goal,projMonthly,projRate]=fields.map(s=>s.trim()?number(s):null);patch={goal,projMonthly,projRate};}
 else{const crash=levels.map(l=>({dd:number(l.dd),pct:number(l.pct)}));if(Math.abs(crash.reduce((s,l)=>s+l.pct,0)-100)>=.01)throw Error('Le percentuali devono sommare a 100%');patch={crash};}
 retry.current={p_request_id:Crypto.randomUUID(),p_operation_id:Crypto.randomUUID(),p_rule:kind,p_expected:expected,p_patch:patch};setPending(true);}
 const r=await client.rpc('pac_v2_save_rule',retry.current);if(r.error)throw r.error;if(r.data?.accepted!==1)throw Error('Ricevuta inattesa: ripeti la richiesta identica');retry.current=null;if(live.current){setPending(false);setKind(null);await onSaved();setMessage('Impostazioni salvate. Revisione precedente conservata.');}}
 const label=(s:string)=><Text style={{color:c.ink,lineHeight:21}}>{s}</Text>;
 const field={borderWidth:1,borderColor:c.line,borderRadius:12,padding:12,color:c.ink,backgroundColor:c.panel};
 const btn=(s:string,fn:()=>void,disabled=false)=><Pressable disabled={busy||disabled} onPress={fn} style={{padding:12,borderRadius:12,backgroundColor:c.accent,opacity:busy||disabled?.5:1}}><Text style={{color:c.accentInk,fontWeight:'700',textAlign:'center'}}>{s}</Text></Pressable>;
 const names=kind==='pac'?['Budget mensile €','Obiettivo crescita €','Investimento minimo €']:['Obiettivo patrimonio €','Versamento mensile €','Rendimento annuo ipotizzato %'];
 return <View style={{gap:10,padding:16,borderWidth:1,borderRadius:18,borderColor:c.line,backgroundColor:c.panel}}><Text style={{color:c.ink,fontSize:19,fontWeight:'700'}}>Impostazioni del piano</Text>{label('Le modifiche creano revisioni. I valori iniziali e lo storico non vengono sovrascritti.')}
 {!kind?<>{btn('Regole PAC',()=>prepare('pac'),!rule('pac'))}{btn('Correzioni di mercato',()=>prepare('crash'),!rule('crash'))}{btn('Proiezione obiettivo',()=>prepare('settings'),!rule('settings'))}</>:<>{label('Revisione attuale '+expected)}
 {kind==='crash'?<>{levels.map((l,i)=><View key={i} style={{gap:5}}>{label('Soglia di ribasso %')}<TextInput value={l.dd} editable={!busy&&!pending} keyboardType="numbers-and-punctuation" onChangeText={v=>setLevels(a=>a.map((x,j)=>j===i?{...x,dd:v}:x))} style={field}/>{label('Quota riserva %')}<TextInput value={l.pct} editable={!busy&&!pending} keyboardType="decimal-pad" onChangeText={v=>setLevels(a=>a.map((x,j)=>j===i?{...x,pct:v}:x))} style={field}/>{btn('Rimuovi soglia',()=>setLevels(a=>a.filter((_,j)=>j!==i)),pending||levels.length<=1)}</View>)}{btn('Aggiungi soglia',()=>setLevels(a=>[...a,{dd:'',pct:''}]),pending||levels.length>=20)}{label('Totale quote: '+levels.reduce((a,l)=>a+(Number(l.pct.replace(',','.'))||0),0)+'% (richiesto 100%)')}</>:names.map((n,i)=><View key={i}>{label(n)}<TextInput value={fields[i]??''} editable={!busy&&!pending} keyboardType="numbers-and-punctuation" onChangeText={v=>setFields(a=>a.map((x,j)=>i===j?v:x))} style={field}/></View>)}
 {btn(pending?'Ripeti salvataggio identico':'Salva impostazioni',()=>void run(save))}{btn(pending?'Ricarica e abbandona richiesta':'Annulla',()=>void run(async()=>{if(pending)await onSaved();retry.current=null;setPending(false);setKind(null);}))}</>}
 {message&&label(message)}</View>;
}
