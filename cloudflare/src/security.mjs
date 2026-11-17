export const SECURITY_HEADERS={
  'X-Content-Type-Options':'nosniff',
  'Referrer-Policy':'strict-origin-when-cross-origin',
  'Permissions-Policy':'camera=(), microphone=(), geolocation=(), payment=(), usb=()',
  'X-Frame-Options':'DENY',
  'Strict-Transport-Security':'max-age=31536000',
  'Cross-Origin-Resource-Policy':'same-origin',
  'Cross-Origin-Opener-Policy':'same-origin'
};
export const API_CSP="default-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'";
const parameters={
  '/api/schedule':['date'], '/api/game':['date','game'], '/api/model':[], '/api/health':[], '/api/today':[], '/api/context':[],
  '/api/moneylines':[], '/api/betting':['date'], '/api/picks':['date'], '/api/archive':['month'], '/api/vegas':['month'], '/api/upsets':['month'],
  '/api/compare':['home','away','date','home_rest','away_rest'], '/api/automation/darko':[]
};
const clients=new Map();
export function requestGuard(request,url,now=Date.now()) {
  if(url.href.length>2048) return {status:414,message:'Request URL is too long.'};
  const allowed=parameters[url.pathname];
  if(!allowed) return {status:404,message:'Not found.'};
  const methods=url.pathname==='/api/automation/darko'?'GET, POST':'GET';
  if(!methods.split(', ').includes(request.method)) return {status:405,message:'Method not allowed.',headers:{Allow:methods}};
  for(const name of url.searchParams.keys()) if(!allowed.includes(name)||url.searchParams.getAll(name).length!==1)
    return {status:400,message:'Choose one supported value per query parameter.'};
  // Best-effort isolate-local throttling; this is not a distributed quota or DDoS boundary.
  const ip=request.headers.get('CF-Connecting-IP')??'unknown';
  const automation=url.pathname==='/api/automation/darko';
  const key=`${automation?'automation':'public'}:${ip.slice(0,64)}`;
  let entry=clients.get(key);
  if(!entry||entry.until<=now) {
    if(clients.size>=2048) clients.delete(clients.keys().next().value);
    entry={until:now+60000,count:0};clients.set(key,entry);
  }
  if(++entry.count>(automation?20:180)) return {status:429,message:'Too many requests. Please try again shortly.',
    headers:{'Retry-After':String(Math.max(1,Math.ceil((entry.until-now)/1000)))}};
  return null;
}
export class RefreshBodyError extends Error {
  constructor(message,status) {super(message);this.status=status;}
}
const bodyError=(message,status)=>new RefreshBodyError(message,status);
export async function readRefreshBody(request,{maxBytes=524288,timeoutMs=15000}={}) {
  if(request.headers.get('Content-Type')?.split(';')[0].trim().toLowerCase()!=='application/json')
    throw bodyError('Use application/json for refresh uploads.',415);
  const length=request.headers.get('Content-Length');
  if(length!==null&&!/^\d+$/.test(length)) throw bodyError('Invalid content length.',400);
  if(length!==null&&Number(length)>maxBytes) throw bodyError('Refresh payload is too large.',413);
  const reader=request.body?.getReader();
  if(!reader) throw bodyError('A JSON object is required.',400);
  let timer;
  try {
    const deadline=new Promise((_,reject)=>{timer=setTimeout(()=>{
      reject(bodyError('Refresh upload timed out.',408));void reader.cancel().catch(()=>{});
    },timeoutMs);});
    const chunks=[];let size=0;
    while(true) {
      const {value,done}=await Promise.race([reader.read(),deadline]);
      if(done) break;
      size+=value.byteLength;
      if(size>maxBytes) throw bodyError('Refresh payload is too large.',413);
      chunks.push(value);
    }
    const bytes=new Uint8Array(size);let offset=0;
    for(const chunk of chunks) {bytes.set(chunk,offset);offset+=chunk.byteLength;}
    let input;
    try {input=JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(bytes));}
    catch {throw bodyError('Invalid JSON refresh payload.',400);}
    if(!input||typeof input!=='object'||Array.isArray(input)) throw bodyError('A JSON object is required.',400);
    return input;
  } finally {clearTimeout(timer);void reader.cancel().catch(()=>{});reader.releaseLock();}
}
