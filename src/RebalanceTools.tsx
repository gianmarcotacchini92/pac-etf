import React,{useEffect,useRef,useState} from 'react';
import {View,Text,TextInput,Pressable,useWindowDimensions} from 'react-native';
import * as Crypto from 'expo-crypto';
import {client} from './client';
import {euro,type Holding,type ReadModel} from './read-model';
import {rebalance} from '../engine/rebalance.mjs';
type Theme={bg:string;panel:string;ink:string;muted:string;line:string;accent:string;accentInk:string;warn:string};
type Position={h:Holding;value:number|null};
type Settings=ReadModel['rules'][number];
type Request={p_request_id:string;p_changes:{holding_id:string;expected_revision:number;operation_id:string;target:string}[];p_amount:string;p_settings_expected:number;p_settings_op:string};
const str=(v:unknown)=>typeof v==='string'||typeof v==='number'?String(v):'';
const normalize=(s:string)=>s.trim().replace(',','.');
const targetValid=(s:string)=>s===''||/^\d{1,3}([.]\d{1,4})?$/.test(normalize(s))&&Number(normalize(s))<=100;
const amountValid=(s:string)=>s===''||/^\d{1,12}([.]\d{1,2})?$/.test(normalize(s));
export default function RebalanceTools({positions,settings,suggested,c,enabled,onSaved}:{positions:Position[];settings?:Settings;suggested:number|null;c:Theme;enabled:boolean;onSaved:()=>Promise<void>}){
 const wide=useWindowDimensions().width>=900;
 const [targets,setTargets]=useState<Record<string,string>>(()=>Object.fromEntries(positions.map(p=>[p.h.holding_id,str(p.h.payload.target)])));
 const [amount,setAmount]=useState(str(settings?.payload.allocAmount)),[busy,setBusy]=useState(false),[pending,setPending]=useState(false),[message,setMessage]=useState('');
 const retry=useRef<Request|null>(null),lock=useRef(false),live=useRef(true);
 useEffect(()=>{live.current=true;return()=>{live.current=false;};},[]);
 const version=JSON.stringify([settings?.revision,positions.map(p=>[p.h.holding_id,p.h.revision])]);
 useEffect(()=>{if(!retry.current){setTargets(Object.fromEntries(positions.map(p=>[p.h.holding_id,str(p.h.payload.target)])));setAmount(str(settings?.payload.allocAmount));}},[version]);
 const complete=positions.length>0&&positions.every(p=>p.value!==null&&Number.isFinite(p.value)&&p.value>=0);
 const valid=positions.every(p=>targetValid(targets[p.h.holding_id]??''))&&amountValid(amount);
 const ts=positions.map(p=>Number(normalize(targets[p.h.holding_id]??''))),targetSum=ts.reduce((a,b)=>a+b,0);
 const result=complete&&valid?rebalance(positions.map(p=>p.value!),ts,Number(normalize(amount))):null;
 const total=result?.invest?.reduce((a,b)=>a+b,0);
 const field={borderWidth:1,borderColor:c.line,borderRadius:8,padding:10,color:c.ink,backgroundColor:c.bg};
 const btn=(s:string,fn:()=>void,disabled=false,secondary=false)=><Pressable accessibilityRole="button" disabled={disabled||busy} onPress={fn} style={{padding:11,borderRadius:10,backgroundColor:secondary?c.bg:c.accent,opacity:disabled||busy?.5:1}}><Text style={{color:secondary?c.ink:c.accentInk,fontWeight:'700',textAlign:'center'}}>{s}</Text></Pressable>;
 async function save(){
 if(lock.current||!settings||!enabled)return;lock.current=true;setBusy(true);setMessage('');
 try{if(!retry.current){if(!valid)throw Error('Controlla importo e percentuali');retry.current={p_request_id:Crypto.randomUUID(),p_changes:positions.filter(p=>normalize(targets[p.h.holding_id]??'')!==normalize(str(p.h.payload.target))).map(p=>({holding_id:p.h.holding_id,expected_revision:p.h.revision,operation_id:Crypto.randomUUID(),target:normalize(targets[p.h.holding_id]??'')})),p_amount:normalize(amount),p_settings_expected:settings.revision,p_settings_op:Crypto.randomUUID()};setPending(true);}
 const r=await client.rpc('pac_v2_save_allocation',retry.current);if(r.error)throw r.error;if(r.data?.accepted!==retry.current.p_changes.length+1)throw Error('Ricevuta inattesa: riprova la stessa richiesta');
 retry.current=null;if(live.current){setPending(false);setMessage('Obiettivi e importo salvati.');await onSaved();}
 }catch(e){if(live.current)setMessage(e instanceof Error?e.message:typeof e==='object'&&e&&'message' in e?String(e.message):String(e));}finally{lock.current=false;if(live.current)setBusy(false);}
 }
 const pct=(v:number)=>Number.isFinite(v)?v.toLocaleString('it-IT',{maximumFractionDigits:2})+'%':'—';
 return <View style={{backgroundColor:c.panel,borderWidth:1,borderColor:c.line,borderRadius:16,padding:18,gap:12}}><Text style={{color:c.ink,fontSize:19,fontWeight:'700'}}>Strumenti di ribilanciamento</Text>
 <View style={{flexDirection:wide?'row':'column',alignItems:wide?'flex-end':'stretch',gap:10}}><View style={{flex:1,gap:4}}><Text style={{color:c.muted,fontSize:12}}>Importo da investire (€)</Text><TextInput accessibilityLabel="Importo ribilanciamento" value={amount} onChangeText={setAmount} editable={!busy&&!pending} keyboardType="decimal-pad" placeholder="es. 150" placeholderTextColor={c.muted} style={field}/></View>{btn('Usa importo PAC calcolato',()=>setAmount(suggested!.toFixed(2)),suggested==null||pending,true)}{enabled&&btn(pending?'Riprova salvataggio':'Salva obiettivi',()=>void save(),(!valid&&!pending)||!settings)}</View>
 <Text style={{color:c.muted,fontSize:12}}>Distribuisce il nuovo investimento in proporzione agli scostamenti dalle percentuali obiettivo. Nessuna vendita o ordine automatico.</Text>
 {wide&&<View style={{flexDirection:'row',gap:12,paddingVertical:8,borderBottomWidth:1,borderColor:c.line}}>{[['Asset',2.4],['Attuale %',1],['Obiettivo %',1],['Da investire',1.2]].map(([label,flex])=><Text key={label} style={{flex:Number(flex),color:c.muted,fontSize:12,fontWeight:'600',textAlign:label==='Asset'?'left':'right'}}>{label}</Text>)}</View>}
 {positions.map(({h},i)=><View key={h.holding_id} style={{flexDirection:wide?'row':'column',alignItems:wide?'center':'stretch',gap:12,paddingVertical:8,borderBottomWidth:1,borderColor:c.line}}><Text style={{flex:wide?2.4:undefined,color:c.ink,fontWeight:'600'}}>{String(h.payload.name??h.isin??'Asset')}</Text><View style={{flex:1,alignItems:wide?'flex-end':'flex-start'}}>{!wide&&<Text style={{color:c.muted,fontSize:12}}>Attuale</Text>}<Text style={{color:c.ink}}>{result?pct(result.current[i]):'—'}</Text></View><View style={{flex:1}}>{!wide&&<Text style={{color:c.muted,fontSize:12}}>Obiettivo %</Text>}<TextInput accessibilityLabel={'Obiettivo '+String(h.payload.name??h.isin??'Asset')} value={targets[h.holding_id]??''} onChangeText={v=>setTargets(prev=>({...prev,[h.holding_id]:v}))} editable={!busy&&!pending} keyboardType="decimal-pad" placeholder="0" placeholderTextColor={c.muted} style={[field,{textAlign:wide?'right':'left'}]}/></View><View style={{flex:1.2,alignItems:wide?'flex-end':'flex-start'}}>{!wide&&<Text style={{color:c.muted,fontSize:12}}>Da investire</Text>}<Text style={{color:c.accent,fontWeight:'700'}}>{euro(result?.invest?.[i])}</Text></View></View>)}
 <View style={{flexDirection:'row',flexWrap:'wrap',justifyContent:'space-between',gap:8}}><Text style={{color:Math.abs(targetSum-100)<0.00005?c.ink:c.warn,fontWeight:'600'}}>Somma obiettivi: {pct(targetSum)}</Text><Text style={{color:c.ink,fontWeight:'700'}}>Totale da investire: {euro(total)}</Text></View>
 {!complete&&<Text style={{color:c.warn}}>Servono prezzi in EUR per tutte le posizioni.</Text>}{!valid&&<Text style={{color:c.warn}}>Inserisci percentuali da 0 a 100 e un importo valido.</Text>}{valid&&Math.abs(targetSum-100)>=0.00005&&<Text style={{color:c.warn}}>Completa gli obiettivi fino al 100% per calcolare gli importi.</Text>}{pending&&btn('Ricarica dati e abbandona richiesta',()=>{void(async()=>{try{await onSaved();retry.current=null;setPending(false);setMessage('Richiesta abbandonata: controlla i dati salvati.');}catch{setMessage('Ricarica non riuscita.');}})();},false,true)}{message&&<Text style={{color:c.muted}} accessibilityLiveRegion="polite">{message}</Text>}</View>;
}
