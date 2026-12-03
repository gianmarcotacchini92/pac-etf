// Sliding 30-day inactivity limit. Token refresh is not user activity.
export const MAX_IDLE=30*24*60*60*1000;
export function createSessionStorage(io,clock=()=>Date.now(),sessionKey='pac.etf.auth.v2'){
 const activityKey=sessionKey+'.activity';
 const valid=(last,now)=>Number.isFinite(last)&&last>0&&last<=now&&now-last<MAX_IDLE;
 async function active(){return valid(Number(await io.read(activityKey)),clock());}
 async function clear(){await io.remove(sessionKey);await io.remove(activityKey);}
 return {
  sessionKey,
  async begin(){await clear();await io.write(activityKey,String(clock()));},
  async active(){return active();},
  async touch(){if(!await active())return false;await io.write(activityKey,String(clock()));return true;},
  async clear(){await clear();},
  async getItem(k){if(k===sessionKey&&!await active()){await io.remove(k);return null;}return io.read(k);},
  async setItem(k,v){if(k===sessionKey&&!await active())return;await io.write(k,v);},
  async removeItem(k){if(k===sessionKey)await clear();else await io.remove(k);}
 };
}
