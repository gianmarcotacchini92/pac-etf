import React,{useState} from 'react';
import {View,Text,TextInput,Pressable,Platform} from 'react-native';
import * as DocumentPicker from 'expo-document-picker';
import {File,Paths} from 'expo-file-system';
import * as Sharing from 'expo-sharing';
import {client} from './client';
import {inspectBackup,encryptText,decryptText} from './backup-native';
type Theme={bg:string;panel:string;ink:string;muted:string;line:string;accent:string;accentInk:string;warn:string};
export default function BackupScreen({owner,c}:{owner:string;c:Theme}){
 const [password,setPassword]=useState(''),[confirmation,setConfirmation]=useState(''),[busy,setBusy]=useState(false),[message,setMessage]=useState(''),[counts,setCounts]=useState<{name:string;count:number}[]|null>(null);
 async function run(fn:()=>Promise<void>){if(busy)return;setBusy(true);setMessage('');setCounts(null);try{await fn();}catch(e){setMessage(e instanceof Error?e.message:typeof e==='object'&&e&&'message' in e?String(e.message):String(e));}finally{setBusy(false);}}
 async function exportFile(){if(password!==confirmation)throw Error('Le password non coincidono');const r=await client.rpc('pac_v2_export_text');if(r.error)throw r.error;if(typeof r.data!=='string')throw Error('Risposta backup non valida');const rows=inspectBackup(r.data,owner);const encrypted=await encryptText(r.data,password);if(await decryptText(encrypted,password)!==r.data)throw Error('Verifica cifratura fallita');const name='pac-etf-'+new Date().toISOString().replace(/[:.]/g,'-')+'.json';
 if(Platform.OS==='web'){const url=URL.createObjectURL(new Blob([encrypted],{type:'application/json'}));try{const a=document.createElement('a');a.href=url;a.download=name;a.click();}finally{URL.revokeObjectURL(url);}}else{if(!await Sharing.isAvailableAsync())throw Error('Condivisione non disponibile');const f=new File(Paths.cache,name);f.create({overwrite:false});try{f.write(encrypted);await Sharing.shareAsync(f.uri,{mimeType:'application/json'});}finally{f.delete();}}
 setCounts(rows);setMessage('Backup generato e decifrato per verifica. Controlla che il file sia stato salvato fuori dall’app.');setPassword('');setConfirmation('');
 }
 async function verifyFile(){const r=await DocumentPicker.getDocumentAsync({type:['application/json','text/plain'],multiple:false,copyToCacheDirectory:Platform.OS!=='web'});if(r.canceled)return;const a=r.assets[0];let raw:string;if(Platform.OS==='web'){if((a.size??0)>24004096)throw Error('File troppo grande');raw=a.file?await a.file.text():await(await fetch(a.uri)).text();}else{const f=new File(a.uri);try{if((a.size??0)>24004096)throw Error('File troppo grande');raw=await f.text();}finally{f.delete();}}const exact=await decryptText(raw,password);setCounts(inspectBackup(exact,owner));setMessage('Backup leggibile e appartenente al tuo account. Nessun dato modificato.');setPassword('');setConfirmation('');}
 const field={borderWidth:1,borderColor:c.line,borderRadius:12,padding:12,color:c.ink,backgroundColor:c.panel};
 const label=(s:string)=><Text style={{color:c.ink,lineHeight:21}}>{s}</Text>;
 const btn=(s:string,fn:()=>Promise<void>,disabled=false)=><Pressable disabled={busy||disabled} onPress={()=>void run(fn)} style={{padding:14,borderRadius:12,backgroundColor:c.accent,opacity:busy||disabled?.5:1}}><Text style={{color:c.accentInk,fontWeight:'700',textAlign:'center'}}>{s}</Text></Pressable>;
 return <View style={{gap:12,padding:16,borderWidth:1,borderColor:c.line,borderRadius:18,backgroundColor:c.panel}}>{label('Backup indipendente cifrato AES-256-GCM. Conserva file e password separatamente. La password non è recuperabile.')}{label('L’esportazione include anche tutte le revisioni e gli archivi originali.')}
 <TextInput value={password} onChangeText={setPassword} secureTextEntry placeholder="Password backup (min. 12 caratteri)" placeholderTextColor={c.muted} style={field}/><TextInput value={confirmation} onChangeText={setConfirmation} secureTextEntry placeholder="Ripeti password per esportare" placeholderTextColor={c.muted} style={field}/>
 {btn('Esporta backup cifrato',exportFile,password.length<12||password!==confirmation)}{btn('Verifica un backup salvato',verifyFile,password.length<12)}{busy&&label('Elaborazione…')}{message&&label(message)}{counts?.map(r=><View key={r.name}>{label(r.name+': '+r.count)}</View>)}{label('Il ripristino definitivo dall’app non è ancora abilitato.')}</View>;
}
