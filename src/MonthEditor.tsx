import React,{useEffect,useRef,useState} from 'react';
import {View,Text,TextInput,Pressable} from 'react-native';
import * as Crypto from 'expo-crypto';
import {client} from './client';
import {euro,type Month} from './read-model';
type Theme={bg:string;panel:string;ink:string;muted:string;line:string;accent:string;accentInk:string;warn:string};
type Key='observed'|'rInvest'|'rToLiq'|'rFromLiq'|'rDeposit';
type Values=Record<Key,string>;
type Request={p_request_id:string;p_operation_id:string;p_month:string;p_expected:number;p_values:Values};
const fields:{key:Key;label:string}[]=[{key:'observed',label:'Valore ETF prima del versamento'},{key:'rDeposit',label:'Denaro nuovo versato'},{key:'rInvest',label:'Quota investita'},{key:'rToLiq',label:'Accantonata nella riserva'},{key:'rFromLiq',label:'Prelevata dalla riserva'}];
const blank:Values={observed:'',rInvest:'',rToLiq:'0',rFromLiq:'0',rDeposit:''};
const currentMonth=()=>{const d=new Date();return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0');};
const errorText=(e:unknown)=>e instanceof Error?e.message:typeof e==='object'&&e&&'message' in e?String(e.message):String(e);
export default function MonthEditor({months,c,onSaved,enabled}:{months:Month[];c:Theme;onSaved:()=>Promise<void>;enabled:boolean}){
 const [month,setMonth]=useState(currentMonth),[values,setValues]=useState<Values>(blank),[expected,setExpected]=useState<number|null>(null),[busy,setBusy]=useState(false),[message,setMessage]=useState(''),[history,setHistory]=useState<Month[]|null>(null),[check,setCheck]=useState(''),[pending,setPending]=useState(false);
 const retry=useRef<Request|null>(null),live=useRef(true);
 useEffect(()=>{live.current=true;return()=>{live.current=false;};},[]);
 const existing=months.find(m=>m.month===month+'-01');
 const validMonth=/^\d{4}-(0[1-9]|1[0-2])$/.test(month)&&Number(month.slice(0,4))>=1900&&Number(month.slice(0,4))<=2199;
 const validAmount=(k:Key,v:string)=>/^-?[0-9]{1,14}(\.[0-9]{1,2})?$/.test(v)&&(!['rInvest','rToLiq','rFromLiq'].includes(k)||Number(v)>=0);
 const normalized=Object.fromEntries(fields.map(f=>[f.key,values[f.key].trim().replace(',','.')])) as Values;
 const validValues=fields.every(f=>validAmount(f.key,normalized[f.key]));
 async function run(fn:()=>Promise<void>){if(busy)return;setBusy(true);setMessage('');try{await fn();}catch(e){if(live.current)setMessage(errorText(e));}finally{if(live.current)setBusy(false);}}
 function prepare(){if(!validMonth||existing?.archived)throw Error('Mese non valido o archiviato');setExpected(existing?.revision??0);const v={...blank};if(existing){v.observed=String(existing.observed);for(const k of ['rInvest','rToLiq','rFromLiq','rDeposit'] as const){const x=existing.payload[k];v[k]=x===undefined||x===null?'':String(x);}}setValues(v);setCheck('');setHistory(null);retry.current=null;setPending(false);}
 async function save(){if(!enabled||expected===null||check!=='SALVA'||!validValues||!validMonth)throw Error('Completa tutti i valori e la conferma');if(!retry.current){retry.current={p_request_id:Crypto.randomUUID(),p_operation_id:Crypto.randomUUID(),p_month:month+'-01',p_expected:expected,p_values:normalized};setPending(true);}const exact=retry.current;const r=await client.rpc('pac_v2_save_month',exact);if(r.error)throw r.error;if(r.data?.accepted!==1)throw Error('Ricevuta inattesa: ripeti la stessa richiesta');retry.current=null;if(live.current){setPending(false);setExpected(null);setCheck('');setHistory(null);setMessage('Mese salvato. Versioni precedenti conservate.');await onSaved();}}
 async function showHistory(){const r=await client.rpc('pac_v2_month_revisions',{p_month:month+'-01'});if(r.error)throw r.error;if(!Array.isArray(r.data))throw Error('Risposta non valida');if(live.current)setHistory(r.data);}
 const field={borderWidth:1,borderColor:c.line,borderRadius:12,padding:12,color:c.ink,backgroundColor:c.panel};
 const label=(s:string)=> <Text style={{color:c.ink,lineHeight:21}}>{s}</Text>;
 const btn=(s:string,fn:()=>void,disabled=false)=><Pressable disabled={busy||disabled} onPress={fn} style={{padding:13,borderRadius:12,backgroundColor:c.accent,opacity:busy||disabled?.5:1}}><Text style={{color:c.accentInk,fontWeight:'700',textAlign:'center'}}>{s}</Text></Pressable>;
 return <View style={{gap:10,padding:16,borderWidth:1,borderRadius:18,borderColor:c.line,backgroundColor:c.panel}}><Text style={{color:c.ink,fontWeight:'700',fontSize:19}}>Registrazione mensile</Text>
 {!enabled?label('Completa la prima importazione e verifica lo storico prima di inserire nuovi mesi.'): <>{label('Inserisci valori effettivi. Ogni modifica crea una nuova revisione, senza cancellare quella precedente.')}<TextInput accessibilityLabel="Mese YYYY-MM" value={month} onChangeText={v=>{setMonth(v);setExpected(null);setHistory(null);setCheck('');}} editable={!busy&&!pending} placeholder="AAAA-MM" placeholderTextColor={c.muted} style={field}/>{btn(existing?'Carica mese per modifica':'Prepara nuovo mese',()=>void run(async()=>prepare()),!validMonth||pending||!!existing?.archived)}{btn('Visualizza revisioni',()=>void run(showHistory),!validMonth||pending||!existing)}
 {existing?.archived&&label('Mese archiviato: nessuna modifica automatica.')}
 {history&&<>{history.map(m=><View key={m.revision} style={{gap:3,borderTopWidth:1,borderColor:c.line,paddingTop:8}}>{label('Revisione '+m.revision+(m.archived?' · archiviata':''))}{label('Valore osservato: '+euro(m.observed)+' · Versato: '+euro(m.payload.rDeposit))}</View>)}</>}
 {expected!==null&&<>{label(expected===0?'Nuovo mese':'Modifica revisione '+expected)}{fields.map(f=><View key={f.key} style={{gap:4}}>{label(f.label+' (€)')}<TextInput accessibilityLabel={f.label} keyboardType="decimal-pad" value={values[f.key]} editable={!busy&&!pending} onChangeText={v=>{setValues(old=>({...old,[f.key]:v}));setCheck('');}} style={field}/></View>)}{label('Controlla i valori rispetto ai movimenti effettivi, poi digita SALVA.')}<TextInput value={check} editable={!busy&&!pending} onChangeText={setCheck} autoCapitalize="characters" style={field}/>{btn(pending?'Ripeti richiesta identica':'Salva nuova revisione',()=>void run(save),!validValues||check!=='SALVA')}{btn(pending?'Abbandona richiesta e ricarica archivio':'Annulla',()=>void run(async()=>{if(pending)await onSaved();retry.current=null;setPending(false);setExpected(null);setCheck('');}))}</>}
 </>}{busy&&label('Elaborazione…')}{message&&label(message)}</View>;
}
