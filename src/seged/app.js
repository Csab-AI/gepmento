import {VALASZOK} from './valaszok.js';
const $=id=>document.getElementById(id);
const tiszta=s=>s.toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g,'').replace(/\s+/g,' ');
let ai=null,foglalt=false,gep={},rendszer='mint';
const valasz=v=>(rendszer==='antix'&&v.x)?v.x:v.a;
const ERZEKENY=/jelsz|bankkartya|kartyaszam|pin ?kod|szamlaszam|cvc/;
const VESZELY=/sudo|terminal|parancs|torol.*rendszer|formaz|bios|uefi|rm -|dd if=|mkfs/;

function legjobb(k){ // a kérdéshez legjobban illő kész válasz és a pontszáma
  const x=tiszta(k);let max=0,hol=-1;
  VALASZOK.forEach((v,i)=>{let p=0;for(const s of v.k)if(s.length<=4?new RegExp('(^|[^a-z])'+s).test(x):x.includes(s))p+=2+s.length/20;
    if(tiszta(v.q)===x)p+=10;if(p>max){max=p;hol=i}});
  return [hol,max];
}
function buborek(cim,szoveg,osztaly=''){const d=document.createElement('div'),b=document.createElement('b'),t=document.createElement('span');
  d.className='buborek '+osztaly;b.textContent=cim;t.textContent=szoveg;d.append(b,t);$('uzenetek').append(d);$('uzenetek').scrollTop=1e9;return t}
function zar(v){foglalt=v;for(const x of ['kuld','ai'])$(x).disabled=v}

async function kerdez(k){
  if(foglalt||!k)return;$('kerdes').value='';buborek('Te',k,'te');
  const [i,pont]=legjobb(k);
  if(i>=0&&pont>=2){buborek('Kész válasz · '+VALASZOK[i].q,valasz(VALASZOK[i]));return}
  if(ERZEKENY.test(tiszta(k))){buborek('Segéd','Jelszót, PIN-kódot vagy kártyaadatot soha ne írj ide, és senkinek ne add meg üzenetben. Ha a jelszavaddal van gond, nézd meg a bal oldalon a Beállítások témakört.');return}
  if(VESZELY.test(tiszta(k))){buborek('Segéd','Ebben nem segítek: a rendszer mély beállításaihoz (terminál, BIOS, lemezek) kérj meg egy hozzáértő embert.');return}
  if(!ai){buborek('Segéd',(i>=0?'Talán ez segít: '+VALASZOK[i].q+'\n\n'+valasz(VALASZOK[i])+'\n\n':'Erre nincs kész válaszom. ')+
     'Válassz a bal oldali kérdések közül'+(gep.modell?', vagy kapcsold be lent a helyi AI-t (tévedhet).':'.'));return}
  zar(true);const t=buborek('Helyi AI (tévedhet)','Gondolkodom… régebbi gépen ez fél percig is tarthat.','ai');
  try{
    const hatter=i>=0?'Ide tartozó ellenőrzött tudnivaló: '+valasz(VALASZOK[i]):'Ha nem tudod biztosan, mondd azt, hogy nem tudod, és javasold, hogy kérdezzen meg egy hozzáértő ismerőst.';
    const prompt='<|im_start|>system\nEgy felújított számítógép segédje vagy. A gépen '+(rendszer==='antix'?'antiX Linux':'Linux Mint')+
      ' fut. Mindig magyarul, röviden (legfeljebb 4 mondat), egyszerű szavakkal válaszolj egy kezdő felhasználónak. Ne adj terminálparancsot, ne kérj jelszót, ne javasolj törlést vagy BIOS-beállítást. '+hatter+
      '<|im_end|>\n<|im_start|>user\n'+k.replace(/[<>]/g,' ')+' /no_think<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n';
    const r=await ai.createCompletion({prompt,temperature:0.2,max_tokens:180,stop:['<|im_end|>','<|im_start|>','<think>']});
    const ki=r.choices[0].text.trim();
    if(!ki||VESZELY.test(tiszta(ki))||ERZEKENY.test(tiszta(ki))||/```|\/dev\/|https?:\/\/(?!\S*\.(hu|com)\b)/.test(ki)){
      t.textContent=i>=0?valasz(VALASZOK[i]):'Erre nem tudok biztos választ adni. Kérdezz meg egy hozzáértő ismerőst.';t.previousSibling.textContent='Segéd';t.parentElement.className='buborek'}
    else t.textContent=ki;
  }catch(e){console.error(e);t.textContent='A helyi AI nem adott választ. Válassz a bal oldali kérdések közül.'}
  finally{zar(false)}
}

async function aiInditas(){
  if(foglalt)return;if(ai){location.reload();return}
  zar(true);$('allapot').textContent='A modell betöltése… ez régebbi gépen 1–3 percig tart.';
  try{
    const {Wllama}=await import('./engine.js');
    const v=await fetch('modell');if(!v.ok)throw Error('modell');
    const f=await v.blob();
    const w=new Wllama({default:new URL('core.wasm',location.href).href});w.setCompat({wasm:new URL('compat.wasm',location.href).href});
    await w.loadModel([f],{n_ctx:1536,n_threads:Math.max(1,Math.min(4,Math.floor((navigator.hardwareConcurrency||2)/2))),n_batch:128,n_ubatch:128,n_gpu_layers:0,rpc_workers:0});
    ai=w;$('mod').textContent='Kész válaszok + helyi AI ('+gep.modell+')';$('allapot').textContent='A helyi AI fut. Kikapcsoláshoz kattints újra a gombra.';$('ai').textContent='Helyi AI kikapcsolása';
  }catch(e){console.error(e);$('allapot').textContent='A helyi AI nem indult el (kevés a memória, vagy hiányzik a modell). A kész válaszok működnek.'}
  finally{zar(false)}
}

// gyakori kérdések témakörönként
const temak={};VALASZOK.forEach(v=>(temak[v.t]??=[]).push(v));
Object.entries(temak).forEach(([t,lista],n)=>{const d=document.createElement('details');d.open=n<2;const s=document.createElement('summary');s.textContent=t;d.append(s);
  for(const v of lista){const b=document.createElement('button');b.type='button';b.textContent=v.q;b.onclick=()=>kerdez(v.q);d.append(b)}$('lista').append(d)});
$('kilep').onclick=async()=>{try{await fetch('stop',{headers:{'X-Local':'close'}})}catch(e){}document.body.innerHTML='<p style="padding:30px">A segéd leállt, ezt a lapot bezárhatod.</p>'};
$('torol').onclick=()=>$('uzenetek').replaceChildren();
$('ai').onclick=aiInditas;
document.querySelector('form').onsubmit=e=>{e.preventDefault();kerdez($('kerdes').value.trim())};
$('kerdes').onkeydown=e=>{if(e.key==='Enter'&&!e.shiftKey){e.preventDefault();kerdez(e.target.value.trim())}};
try{gep=await (await fetch('spec')).json();rendszer=gep.rendszer||'mint'}catch(e){}
if(!gep.modell){$('ai').disabled=true;$('allapot').textContent='Ezen a gépen csak a kész válaszok érhetők el (a helyi AI-hoz kevés a memória).'}
else if(gep.szabad<1.2){$('ai').disabled=true;$('allapot').textContent='Most kevés a szabad memória a helyi AI-hoz. Zárj be más programokat, és nyisd meg újra a segédet.'}
setInterval(()=>fetch('ping').catch(()=>{}),60000);
buborek('Segéd','Szia! Válassz egy kérdést a bal oldalon, vagy írd le, miben segítsek.');
