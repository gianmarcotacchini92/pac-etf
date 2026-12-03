import React,{useEffect,useState} from 'react';
import {View,Text,Pressable,StyleSheet,useWindowDimensions} from 'react-native';
import {euro} from './read-model';
type Theme={bg:string;panel:string;ink:string;muted:string;line:string;accent:string;accentInk:string;warn:string};
type Point={month:string;value:number;profit:number;contributed:number;estimated:boolean};
type Slice={label:string;value:number};
type Metric='value'|'profit'|'contributed';
const palette=['#315DD9','#8FA8FF','#7959C7','#D1904C','#BC688D','#67758F','#A9AFC1','#514574'];
export default function HistoryChart({points,c}:{points:Point[];c:Theme}){
 const [metric,setMetric]=useState<Metric>('value'),[range,setRange]=useState(12),[selected,setSelected]=useState(-1),[width,setWidth]=useState(0);
 const {width:screenWidth}=useWindowDimensions();
 const last=points.at(-1)?.month;
 const cutoff=last?Number(last.slice(0,4))*12+Number(last.slice(5,7))-range+1:0;
 const visible=points.filter(p=>range===0||Number(p.month.slice(0,4))*12+Number(p.month.slice(5,7))>=cutoff);
 useEffect(()=>{setSelected(-1)},[metric,range,last,points.length]);
 if(!visible.length)return <Text style={{color:c.muted}}>Nessuno storico da visualizzare.</Text>;
 const w=Math.max(1,width||screenWidth-76),h=152,pad=12,plotW=Math.max(1,w-2*pad),vals=visible.map(p=>p[metric]),lo=Math.min(...vals),hi=Math.max(...vals),span=Math.max(hi-lo,Math.abs(hi)*.02,1);
 const x=(i:number)=>pad+(visible.length===1?plotW/2:i/(visible.length-1)*plotW),y=(i:number)=>pad+(hi-vals[i])/span*(h-2*pad)+(hi===lo?(h-2*pad)/2:0);
 const idx=selected>=0&&selected<visible.length?selected:visible.length-1,p=visible[idx];
 const label=(m:string)=>new Date(m+'T12:00:00Z').toLocaleDateString('it-IT',{month:'short',year:'numeric',timeZone:'UTC'});
 const choose=(px:number)=>setSelected(visible.length===1?0:Math.min(visible.length-1,Math.max(0,Math.round((px-pad)/plotW*(visible.length-1)))));
 const chip=(s:string,on:boolean,fn:()=>void)=><Pressable key={s} onPress={fn} accessibilityRole="button" accessibilityState={{selected:on}} style={[styles.chip,{backgroundColor:on?c.accent:c.bg}]}><Text style={{color:on?c.accentInk:c.muted,fontWeight:'600',fontSize:12}}>{s}</Text></Pressable>;
 return <View style={[styles.card,{backgroundColor:c.panel,borderColor:c.line}]}><Text style={{color:c.ink,fontWeight:'700',fontSize:19}}>Andamento storico</Text><View style={styles.row}>{chip('Patrimonio',metric==='value',()=>setMetric('value'))}{chip('Profitto',metric==='profit',()=>setMetric('profit'))}{chip('Versato',metric==='contributed',()=>setMetric('contributed'))}</View><Text style={{color:c.ink,fontSize:32,fontWeight:'700',letterSpacing:-1}}>{euro(p[metric])}</Text><Text style={{color:c.muted,fontSize:12}}>{label(p.month)}{p.estimated?' · stima legacy':''}</Text>
 <View accessibilityLabel="Grafico interattivo, scorri per consultare i mesi" onLayout={e=>setWidth(e.nativeEvent.layout.width)} onStartShouldSetResponder={()=>true} onMoveShouldSetResponder={()=>true} onResponderTerminationRequest={()=>false} onResponderGrant={e=>choose(e.nativeEvent.locationX)} onResponderMove={e=>choose(e.nativeEvent.locationX)} style={{height:h,position:'relative',overflow:'hidden'}}><View pointerEvents="none" style={StyleSheet.absoluteFill}>
 {[0,1,2].map(n=><View key={n} style={{position:'absolute',top:pad+n*(h-2*pad)/2,left:pad,right:pad,height:1,backgroundColor:c.line}}/>)}
 {visible.slice(1).map((_,i)=>{const a=x(i),b=x(i+1),ya=y(i),yb=y(i+1),len=Math.hypot(b-a,yb-ya);return <View key={i} style={{position:'absolute',width:len,height:2.5,backgroundColor:c.accent,left:(a+b-len)/2,top:(ya+yb)/2-1.25,transform:[{rotate:Math.atan2(yb-ya,b-a)+'rad'}]}}/>;})}
 <View style={{position:'absolute',left:x(idx),top:0,bottom:0,width:1,backgroundColor:c.muted}}/><View style={{position:'absolute',left:x(idx)-5,top:y(idx)-5,width:10,height:10,borderRadius:5,backgroundColor:c.accent,borderWidth:2,borderColor:c.panel}}/></View></View>
 <View style={{flexDirection:'row',justifyContent:'space-between'}}><Text style={{color:c.muted,fontSize:11}}>{label(visible[0].month)}</Text><Text style={{color:c.muted,fontSize:11}}>{label(visible.at(-1)!.month)}</Text></View><View style={styles.row}>{[3,6,9,12,0].map(n=>chip(n===0?'Max':n+'M',range===n,()=>setRange(n)))}</View><Text style={{color:c.muted,fontSize:11}}>Tocca e scorri sul grafico per consultare i mesi. Valori storici, non quotazioni live.</Text></View>;
}
export function AllocationChart({slices,complete,c}:{slices:Slice[];complete:boolean;c:Theme}){
 const [selected,setSelected]=useState(-1);const list=slices.filter(s=>Number.isFinite(s.value)&&s.value>0).sort((a,b)=>b.value-a.value);const total=list.reduce((a,s)=>a+s.value,0);const active=selected>=0&&selected<list.length?list[selected]:null;
 if(!complete||!total)return <View style={[styles.card,{backgroundColor:c.panel,borderColor:c.line}]}><Text style={{color:c.ink,fontWeight:'700',fontSize:19}}>Allocazione</Text><Text style={{color:c.muted}}>Servono prezzi validi per tutte le posizioni attive. Nessuna percentuale parziale mostrata.</Text></View>;
 return <View style={[styles.card,{backgroundColor:c.panel,borderColor:c.line}]}><Text style={{color:c.ink,fontWeight:'700',fontSize:19}}>Allocazione</Text><Text style={{color:c.ink,fontSize:26,fontWeight:'800'}}>{euro(active?.value??total)}</Text><Text style={{color:c.muted}}>{active?active.label:'Controvalore stimato delle posizioni'}</Text><View style={{height:16,borderRadius:8,overflow:'hidden',flexDirection:'row'}}>{list.map((s,i)=><Pressable key={i} accessibilityLabel={s.label} onPress={()=>setSelected(selected===i?-1:i)} style={{flex:s.value,backgroundColor:palette[i%palette.length],opacity:selected<0||selected===i?1:.3}}/>)}</View>{list.map((s,i)=><Pressable key={i} onPress={()=>setSelected(selected===i?-1:i)} style={{flexDirection:'row',alignItems:'center',gap:8,paddingVertical:5}}><View style={{width:10,height:10,borderRadius:5,backgroundColor:palette[i%palette.length]}}/><Text numberOfLines={1} style={{flex:1,color:c.ink}}>{s.label}</Text><Text style={{color:c.muted,fontWeight:'600'}}>{(s.value/total*100).toFixed(1)}%</Text></Pressable>)}<Text style={{color:c.muted,fontSize:11}}>Tocca una posizione per evidenziarla. I prezzi manuali o storici possono non essere aggiornati.</Text></View>;
}
const styles=StyleSheet.create({card:{padding:20,borderWidth:1,borderRadius:22,gap:14},row:{flexDirection:'row',flexWrap:'wrap',gap:6},chip:{paddingHorizontal:12,paddingVertical:8,borderRadius:20}});
