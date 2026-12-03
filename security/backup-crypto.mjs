// WebCrypto implementation. Native Android needs its own compatible provider.
const FORMAT='pac-etf-encrypted-backup', VERSION=1, ITERATIONS=600000, MAX=12000000;
const hex=b=>Array.from(b,v=>v.toString(16).padStart(2,'0')).join('');
function unhex(s,min,max=min){
  if(typeof s!=='string'||s.length<min*2||s.length>max*2||s.length%2||!/^[a-f0-9]+$/.test(s))throw Error('Invalid encrypted backup');
  const b=new Uint8Array(s.length/2);for(let i=0;i<b.length;i++)b[i]=parseInt(s.slice(i*2,i*2+2),16);return b;
}
function passwordBytes(password){
  if(typeof password!=='string'||password.length<12||password.length>1024)throw Error('Password must contain 12–1024 characters');
  return new TextEncoder().encode(password);
}
const aad=new TextEncoder().encode(`${FORMAT}:${VERSION}:PBKDF2-SHA256:${ITERATIONS}:AES-256-GCM`);
async function keyFor(crypto,password,salt){
  const bytes=passwordBytes(password);
  try{const base=await crypto.subtle.importKey('raw',bytes,'PBKDF2',false,['deriveKey']);return await crypto.subtle.deriveKey({name:'PBKDF2',hash:'SHA-256',salt,iterations:ITERATIONS},base,{name:'AES-GCM',length:256},false,['encrypt','decrypt']);}finally{bytes.fill(0);}
}
export async function encryptBackup(backup,password,crypto=globalThis.crypto){
  if(!backup||backup.format!=='pac-etf-backup'||backup.version!==1)throw Error('Invalid backup format');
  const plain=new TextEncoder().encode(JSON.stringify(backup));
  try{
    if(plain.length>MAX)throw Error('Backup too large');
    const salt=crypto.getRandomValues(new Uint8Array(16)),iv=crypto.getRandomValues(new Uint8Array(12));
    const key=await keyFor(crypto,password,salt);
    const cipher=new Uint8Array(await crypto.subtle.encrypt({name:'AES-GCM',iv,additionalData:aad,tagLength:128},key,plain));
    return {format:FORMAT,version:VERSION,kdf:'PBKDF2-SHA256',iterations:ITERATIONS,cipher:'AES-256-GCM',salt:hex(salt),iv:hex(iv),data:hex(cipher)};
  }finally{plain.fill(0);}
}
export async function decryptBackup(file,password,crypto=globalThis.crypto){
  if(!file||file.format!==FORMAT||file.version!==VERSION||file.kdf!=='PBKDF2-SHA256'||file.iterations!==ITERATIONS||file.cipher!=='AES-256-GCM')throw Error('Unsupported encrypted backup');
  const salt=unhex(file.salt,16),iv=unhex(file.iv,12),cipher=unhex(file.data,16,MAX+16);
  const key=await keyFor(crypto,password,salt);let plain;
  try{
    plain=new Uint8Array(await crypto.subtle.decrypt({name:'AES-GCM',iv,additionalData:aad,tagLength:128},key,cipher));
    const result=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(plain));
    if(!result||result.format!=='pac-etf-backup'||result.version!==1)throw Error('Invalid backup format');
    return result;
  }catch{throw Error('Wrong password or damaged backup');}finally{plain?.fill(0);}
}
