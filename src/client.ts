import {Platform} from 'react-native';
import * as SecureStore from 'expo-secure-store';
import {createClient} from '@supabase/supabase-js';
import {createSessionStorage} from '../security/session-storage.mjs';
const web=Platform.OS==='web';
const io={
 read:async(k:string)=>web?(typeof window==='undefined'?null:window.localStorage.getItem(k)):SecureStore.getItemAsync(k),
 write:async(k:string,v:string)=>{if(web){if(typeof window!=='undefined')window.localStorage.setItem(k,v);}else await SecureStore.setItemAsync(k,v);},
 remove:async(k:string)=>{if(web){if(typeof window!=='undefined')window.localStorage.removeItem(k);}else await SecureStore.deleteItemAsync(k);}
};
export const sessionStorage=createSessionStorage(io);
// Publishable key only. Session storage is scoped to PAC ETF, not My Money Plan.
export const client=createClient('https://uywevgqbcwladgwmwicv.supabase.co',"sb_publishable_WgLZHHCarOXvbYQm6fZHPQ_zwIHB8vY",{auth:{storage:sessionStorage,storageKey:sessionStorage.sessionKey,persistSession:true,autoRefreshToken:true,detectSessionInUrl:false}});
