import React,{useEffect,useRef,useState} from 'react';
import {AppState,Platform,Pressable,Text,TextInput,View} from 'react-native';
import * as Crypto from 'expo-crypto';
import * as FS from 'expo-file-system/legacy';
import {client} from './client';
import {encryptText,decryptText,inspectBackup} from './backup-native';
type Theme={bg:string;panel:string;ink:string;muted:string;line:string;accent:string;accentInk:string;warn:string};
type WebDirectory={name:string;getFileHandle:(name:string,opts:{create:boolean})=>Promise<{createWritable:()=>Promise<{write:(data:string)=>Promise<void>;close:()=>Promise<void>}>;getFile:()=>Promise<{text:()=>Promise<string>}>}>};
type Destination={kind:'android';uri:string}|{kind:'web';directory:WebDirectory};
type Setup={owner:string;password:string;destination:Destination;due:number};
const DAY=86400000;
async function chooseDestination():Promise<Destination|null>{
 if(Platform.OS==='android'){const r=await FS.StorageAccessFramework.requestDirectoryPermissionsAsync();return r.granted?{kind:'android',uri:r.directoryUri}:null;}
 if(Platform.OS==='web'){const w=window as unknown as {showDirectoryPicker?:(opts:{mode:'readwrite'})=>Promise<WebDirectory>};if(!w.showDirectoryPicker)throw Error('Questo browser non supporta la scelta di cartelle. Usa Chrome sul PC o l’APK Android.');try{return {kind:'web',directory:await w.showDirectoryPicker({mode:'readwrite'})};}catch(e){if(e instanceof Error&&e.name==='AbortError')return null;throw e;}}
 throw Error('Selezione cartella non disponibile su questa piattaforma.');
}
async function writeVerified(d:Destination,name:string,encrypted:string){
 if(d.kind==='android'){const uri=await FS.StorageAccessFramework.createFileAsync(d.uri,name,'application/json');await FS.writeAsStringAsync(uri,encrypted,{encoding:FS.EncodingType.UTF8});if(await FS.readAsStringAsync(uri,{encoding:FS.EncodingType.UTF8})!==encrypted)throw Error('Verifica lettura del file fallita');}
 else{const f=await d.directory.getFileHandle(name,{create:true}),w=await f.createWritable();await w.write(encrypted);await w.close();if(await(await f.getFile()).text()!==encrypted)throw Error('Verifica lettura del file fallita');}
}
export default function PeriodicBackup({owner,c,visible}:{owner:string;c:Theme;visible:boolean}){
 const [password,setPassword]=useState(''),[repeat,setRepeat]=useState(''),[enabled,setEnabled]=useState(false),[busy,setBusy]=useState(false),[message,setMessage]=useState(''),[last,setLast]=useState('');
 const config=useRef<Setup|null>(null),running=useRef(false),live=useRef(true);
 function disable(){config.current=null;setEnabled(false);setPassword('');setRepeat('');}
 async function backup(force=false){const a=config.current;if(!a||running.current||(!force&&Date.now()<a.due))return;if(AppState.currentState==='background'||AppState.currentState==='inactive'||(Platform.OS==='web'&&typeof document!=='undefined'&&document.visibilityState==='hidden'))return;
 running.current=true;setBusy(true);try{
 const r=await client.rpc('pac_v2_export_text');if(r.error)throw r.error;if(typeof r.data!=='string')throw Error('Backup non valido');const raw=r.data,counts=inspectBackup(raw,a.owner);
 if(!counts.some(x=>x.name==='rule_revisions'&&x.count>0))throw Error('Completa prima la migrazione dello storico.');
 const encrypted=await encryptText(raw,a.password);if(await decryptText(encrypted,a.password)!==raw)throw Error('Verifica crittografica fallita');
 if(!live.current||config.current!==a)return;
 const name='pac-etf-auto-'+new Date().toISOString().replace(/[:.]/g,'-')+'-'+Crypto.randomUUID()+'.json';
 await writeVerified(a.destination,name,encrypted);
 if(live.current&&config.current===a){a.due=Date.now()+DAY;setLast(new Date().toISOString());setMessage('Backup cifrato scritto nella cartella scelta e riletto con successo.');}
 }catch(e){if(live.current&&config.current===a){disable();setMessage('Backup automatico sospeso: '+(e instanceof Error?e.message:typeof e==='object'&&e&&'message' in e?String(e.message):String(e)));}}finally{running.current=false;if(live.current)setBusy(false);}}
 async function enable(){if(running.current||password.length<12||password!==repeat)return;setBusy(true);setMessage('');try{const d=await chooseDestination();if(!d||!live.current)return;config.current={owner,password,destination:d,due:0};setEnabled(true);setPassword('');setRepeat('');}catch(e){if(live.current)setMessage(e instanceof Error?e.message:String(e));}finally{if(live.current)setBusy(false);}if(config.current&&live.current)await backup(true);}
 useEffect(()=>{live.current=true;const timer=setInterval(()=>void backup(),60000);const sub=AppState.addEventListener('change',s=>{if(s==='active')void backup();});const change=()=>{if(document.visibilityState==='visible')void backup();};if(Platform.OS==='web'&&typeof document!=='undefined')document.addEventListener('visibilitychange',change);return()=>{live.current=false;config.current=null;clearInterval(timer);sub.remove();if(Platform.OS==='web'&&typeof document!=='undefined')document.removeEventListener('visibilitychange',change);};},[owner]);
 const field={borderWidth:1,borderColor:c.line,borderRadius:12,padding:12,color:c.ink,backgroundColor:c.panel};
 const text=(s:string)=><Text style={{color:c.ink,lineHeight:21}}>{s}</Text>;
 const button=(s:string,fn:()=>void,disabled=false)=><Pressable disabled={busy||disabled} onPress={fn} style={{padding:12,borderRadius:12,backgroundColor:c.accent,opacity:busy||disabled?.5:1}}><Text style={{color:c.accentInk,fontWeight:'700',textAlign:'center'}}>{s}</Text></Pressable>;
 return <View style={{display:visible?'flex':'none',gap:10,padding:16,borderWidth:1,borderRadius:18,borderColor:c.line,backgroundColor:c.panel}}><Text style={{color:c.ink,fontWeight:'700',fontSize:19}}>Backup giornaliero indipendente</Text>
 {text('Scegli una cartella esterna all’app (meglio se sincronizzata o su un supporto indipendente). Cifra e verifica un nuovo file ogni 24 ore durante una sessione attiva; non elimina i precedenti.')}
 {text('Non funziona ad app chiusa o dopo il logout. Password e autorizzazione della cartella non sono salvate: riattivalo alla prossima sessione.')}
 {enabled?<>{text('Attivo per questa sessione')}{button('Esegui ora',()=>void backup(true))}{button('Disattiva',disable)}</>:<><TextInput accessibilityLabel="Password backup periodico" value={password} onChangeText={setPassword} secureTextEntry placeholder="Password (minimo 12 caratteri)" placeholderTextColor={c.muted} style={field}/><TextInput accessibilityLabel="Ripeti password backup periodico" value={repeat} onChangeText={setRepeat} secureTextEntry placeholder="Ripeti password" placeholderTextColor={c.muted} style={field}/>{button('Scegli cartella e attiva backup',()=>void enable(),password.length<12||password!==repeat)}</>}
 {busy&&text('Verifica in corso…')}{last&&text('Ultimo file verificato: '+new Date(last).toLocaleString('it-IT'))}{message&&text(message)}</View>;
}
