// Compose la musique, les effets sonores et les partitions. Usage : node gen.js <0 à 6|sfx> <dossier du jeu>
const fs=require('fs'),path=require('path');
const SR=44100,TAU=Math.PI*2,OUT=process.argv[3]||path.join(__dirname,'..');
let seed=7;const rnd=()=>{seed=(seed*1664525+1013904223)>>>0;return seed/4294967296};
const noise=()=>rnd()*2-1,mtof=m=>440*2**((m-69)/12);
const N={C:0,'C#':1,D:2,'D#':3,E:4,F:5,'F#':6,G:7,'G#':8,A:9,Bb:10,'A#':10,B:11};
const midi=s=>{const m=s.match(/^([A-G][#b]?)(\d)$/);return N[m[1]]+12*(+m[2]+1)};
class Bus{constructor(n){this.n=n;this.L=new Float32Array(n);this.R=new Float32Array(n)}
 add(b,g=1){for(let i=0;i<this.n;i++){this.L[i]+=b.L[i]*g;this.R[i]+=b.R[i]*g}return this}
 mul(e){for(let i=0;i<this.n;i++){this.L[i]*=e[i];this.R[i]*=e[i]}return this}}
const blep=(p,d)=>p<d?(p/=d,p+p-p*p-1):p>1-d?(p=(p-1)/d,p*p+p+p+1):0;
// Voix soustractive : dents de scie désaccordées, filtre passe-bas résonant à enveloppe
function synth(bus,o){const{t,dur,f,v=5,det=.12,spread=.8,a=.004,d=.2,s=.6,r=.12,c0=6000,c1=1500,cd=.15,q=.8,g=.2,sub=0,sq=0,vib=0}=o;
 const st=Math.floor(t*SR),len=Math.floor((dur+r)*SR),ph=[],inc=[],pl=[],pr=[];
 for(let k=0;k<v;k++){const x=v>1?k/(v-1)*2-1:0;ph.push(rnd());inc.push(f*2**(x*det/12)/SR);const p=x*spread*(k%2?1:-1);pl.push(Math.sqrt((1-p)/2));pr.push(Math.sqrt((1+p)/2))}
 let l1=0,l2=0,r1=0,r2=0,G=0,K=1/q,sp=0;const ng=g/Math.sqrt(v),rel=dur*SR;
 for(let i=0;i<len;i++){const n=st+i;if(n>=bus.n)break;const T=i/SR;
  if(i%16===0){const c=Math.min(18000,c1+(c0-c1)*Math.exp(-T/cd));G=Math.tan(Math.PI*c/SR)}
  let e=T<a?T/a:s+(1-s)*Math.exp(-(T-a)/d);if(i>rel)e*=Math.max(0,1-(i-rel)/(r*SR))**2;
  const vb=vib?1+vib*Math.sin(TAU*5.5*T)*Math.min(1,T*3):1;let L=0,R=0;
  for(let k=0;k<v;k++){const dt=inc[k]*vb;let p=ph[k]+=dt;if(p>=1)p=ph[k]-=1;let y=2*p-1-blep(p,dt);
   if(sq){let p2=p+.5;if(p2>=1)p2-=1;y=y*(1-sq)+sq*(y-(2*p2-1-blep(p2,dt)))}L+=y*pl[k];R+=y*pr[k]}
  if(sub){sp+=f/SR;const y=Math.sin(TAU*sp)*sub*Math.sqrt(v);L+=y;R+=y}
  const D=1/(1+G*(G+K));let hp=(L-(K+G)*l1-l2)*D,bp=hp*G+l1;l1=hp*G+bp;let lo=bp*G+l2;l2=bp*G+lo;
  let hq=(R-(K+G)*r1-r2)*D,bq=hq*G+r1;r1=hq*G+bq;let lq=bq*G+r2;r2=bq*G+lq;
  bus.L[n]+=lo*e*ng;bus.R[n]+=lq*e*ng}}
function bell(bus,{t,f,dur=.6,g=.15,ratio=3.5,I=2.2,pan=0}){const st=Math.floor(t*SR),len=dur*SR*2.2|0,l=Math.sqrt((1-pan)/2)*1.3,r=Math.sqrt((1+pan)/2)*1.3;
 for(let i=0;i<len&&st+i<bus.n;i++){const T=i/SR,e=Math.min(1,T/.002)*Math.exp(-T/(dur*.42))*Math.min(1,(len-i)/600);const y=Math.sin(TAU*f*T+I*Math.exp(-T/.09)*Math.sin(TAU*f*ratio*T))*e*g;bus.L[st+i]+=y*l;bus.R[st+i]+=y*r}}
const sample=(s,f)=>{const a=new Float32Array(s*SR|0);for(let i=0;i<a.length;i++)a[i]=f(i/SR,i);return a};
const hpf=(a,c)=>{const k=Math.exp(-TAU*c/SR);let l=0;for(let i=0;i<a.length;i++){l=a[i]*(1-k)+l*k;a[i]-=l}return a};
const lpf=(a,c)=>{const k=Math.exp(-TAU*c/SR);let l=0;for(let i=0;i<a.length;i++){l=a[i]*(1-k)+l*k;a[i]=l}return a};
let kp=0;
const kick=sample(.42,t=>{if(t===0)kp=0;kp+=(47+150*Math.exp(-t/.028)+500*Math.exp(-t/.004))/SR;return Math.tanh(1.7*Math.sin(TAU*kp)*Math.exp(-t/.16))*Math.min(1,(.42-t)/.05)});
const clap=lpf(hpf(sample(.3,t=>{let e=Math.exp(-t/.075);for(const o of[0,.011,.022])if(t>=o)e+=.9*Math.exp(-(t-o)/.004);return noise()*e*.55}),900),8500);
const snr=hpf(sample(.28,t=>noise()*Math.exp(-t/.07)*.75+Math.sin(TAU*(185*t+6*(1-Math.exp(-t/.02))*.3))*Math.exp(-t/.06)*.9),130);
const hat=hpf(sample(.07,t=>noise()*Math.exp(-t/.016)),7500),ohat=hpf(sample(.24,t=>noise()*Math.exp(-t/.075)),6500);
const crash=hpf(sample(1.9,t=>noise()*Math.exp(-t/.5)*Math.min(1,(1.9-t)*4)),4200);
const boom=sample(1.3,t=>Math.sin(TAU*(42*t+4*(1-Math.exp(-t/.09))))*Math.exp(-t/.4));
function hit(b,s,t,g=1,pan=0){const st=Math.round(t*SR),l=g*(1-Math.max(0,pan)),r=g*(1+Math.min(0,pan));for(let i=0;i<s.length&&st+i<b.n;i++){if(st+i<0)continue;b.L[st+i]+=s[i]*l;b.R[st+i]+=s[i]*r}}
function riser(b,t,d,g=.2){const st=t*SR|0,n=d*SR|0;let l=0,r=0;for(let i=0;i<n&&st+i<b.n;i++){const x=i/n,k=1-Math.exp(-TAU*(300+9000*x*x)/SR);const e=x*x*g*Math.min(1,(n-i)/400);const a=noise(),c=noise();l+=(a-l)*k;r+=(c-r)*k;b.L[st+i]+=(l-.3*r)*e*1.6;b.R[st+i]+=(r-.3*l)*e*1.6}}
function reverb(b,room=.84,damp=.35){const o=new Bus(b.n);[['L',0],['R',23]].forEach(([c,sp])=>{const x=b[c],y=o[c];
  for(const d of[1116,1188,1277,1356,1422,1491,1557,1617]){const z=new Float32Array(d+sp);let p=0,l=0;for(let i=0;i<b.n;i++){const q=z[p];y[i]+=q;l=q*(1-damp)+l*damp;z[p]=x[i]*.03+l*room;if(++p===z.length)p=0}}
  for(const d of[556,441,341,225]){const z=new Float32Array(d+sp);let p=0;for(let i=0;i<b.n;i++){const q=z[p],w=y[i];y[i]=q-w;z[p]=w+q*.5;if(++p===z.length)p=0}}hpf(y,220)});return o}
function delay(b,s,fb=.36){const o=new Bus(b.n),n=Math.round(s*SR);for(let i=n;i<b.n;i++){o.L[i]=(b.L[i-n]+b.R[i-n])*.5+o.R[i-n]*fb;o.R[i]=o.L[i-n]*.8}return o}
function wav(file,L,R){const n=L.length,b=Buffer.alloc(44+n*4);b.write('RIFF',0);b.writeUInt32LE(36+n*4,4);b.write('WAVEfmt ',8);b.writeUInt32LE(16,16);b.writeUInt16LE(1,20);b.writeUInt16LE(2,22);b.writeUInt32LE(SR,24);b.writeUInt32LE(SR*4,28);b.writeUInt16LE(4,32);b.writeUInt16LE(16,34);b.write('data',36);b.writeUInt32LE(n*4,40);
 for(let i=0;i<n;i++){b.writeInt16LE(Math.max(-1,Math.min(1,L[i]))*32767|0,44+i*4);b.writeInt16LE(Math.max(-1,Math.min(1,R[i]))*32767|0,46+i*4)}fs.writeFileSync(file,b)}

const B=(n,mel,int,x={})=>({n,mel,int,...x});
const SONGS=[
{id:'heure_doree',title:'Heure dorée',genre:'French house',bpm:112,style:'house',swing:.12,
 ch:[['F2',[53,57,60,64]],['G2',[55,59,62,65]],['E2',[52,55,59,62]],['A2',[57,60,64,67]]],
 mel:{verse:['0:A4:4 6:C5:2 8:E5:6','0:D5:4 6:B4:2 8:G4:6','0:B4:4 6:D5:2 8:G5:6','0:E5:8 10:C5:2 12:B4:2 14:A4:2'],
  hook:['0:E5:3 3:C5:3 6:A4:2 10:C5:2 12:D5:4','0:D5:3 3:B4:3 6:G4:2 10:B4:2 12:D5:2 14:E5:2','0:G5:3 3:E5:3 6:D5:2 8:B4:2 10:D5:2 12:E5:4','0:E5:6 6:D5:2 8:C5:2 10:D5:2 12:C5:2 14:A4:2',
   '0:E5:3 3:C5:3 6:A4:2 10:C5:2 12:E5:4','0:D5:3 3:G5:3 6:D5:2 10:B4:2 12:D5:2 14:G5:2','0:B5:3 3:G5:3 6:E5:2 8:D5:2 10:E5:2 12:G5:4','0:A5:6 6:G5:2 8:E5:2 10:D5:2 12:C5:2 14:A4:2'],
  brk:['0:C5:8 8:E5:8','0:D5:10 12:B4:4','0:B4:8 8:G5:8','0:E5:12 12:C5:4']},
 blocks:[B('Aube','verse',.25,{kick4:1,hat:1}),B('Couplet','verse',.5,{kick:1,clap:1,hat:1,bass:1}),B('Refrain','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1}),B('Pont','brk',.3,{}),B('Refrain final','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1,big:1})]},
{id:'maree_de_minuit',title:'Marée de minuit',genre:'Melodic techno',bpm:128,style:'techno',swing:0,
 ch:[['D2',[50,57,62,65]],['Bb1',[53,58,62,65]],['F2',[53,57,60,65]],['C2',[52,55,60,64]]],
 mel:{verse:['0:A4:3 3:D5:3 6:F5:4 12:E5:4','0:D5:3 3:Bb4:3 6:F4:6 12:Bb4:4','0:A4:3 3:C5:3 6:F5:4 12:G5:4','0:E5:8 8:C5:6'],
  hook:['0:D5:2 2:F5:2 4:A5:3 7:G5:3 10:F5:2 12:E5:2 14:F5:2','0:D5:4 4:F5:2 6:D5:2 8:Bb4:4 12:C5:2 14:D5:2','0:C5:2 2:F5:2 4:A5:3 7:C6:3 10:A5:2 12:G5:2 14:F5:2','0:G5:6 6:E5:2 8:C5:4 12:E5:2 14:C5:2'],
  brk:['0:F5:8 8:E5:8','0:D5:12 12:F5:4','0:A5:8 8:G5:8','0:E5:14']},
 blocks:[B('Large','verse',.25,{hat:1,arp:1}),B('Courant','verse',.55,{kick:1,clap:1,hat:1,bass:1,arp:1}),B('Déferlante','hook',1,{kick:1,clap:1,hat:2,bass:1,arp:1,stab:1}),B('Ressac','brk',.3,{arp:1}),B('Montée','verse',.65,{kick:1,clap:1,hat:2,bass:1,arp:1}),B('Déferlante finale','hook',1,{kick:1,clap:1,hat:2,bass:1,arp:1,stab:1,big:1})]},
{id:'totalite',title:'Totalité',genre:'Drum & bass',bpm:174,style:'dnb',swing:0,
 ch:[['D2',[50,54,57,61]],['E2',[52,56,59,62]],['C#2',[49,56,59,64]],['F#2',[54,57,61,64]]],
 mel:{verse:['0:F#5:6 6:E5:2 8:C#5:8','0:E5:6 6:F#5:2 8:B4:8','0:G#5:6 6:E5:2 8:C#5:8','0:A5:4 4:G#5:4 8:F#5:4 12:C#5:4'],
  hook:['0:A5:2 2:F#5:2 4:C#5:4 8:D5:2 10:F#5:2 12:A5:4','0:G#5:2 2:E5:2 4:B4:4 8:E5:2 10:G#5:2 12:B5:4','0:G#5:3 3:E5:3 6:C#5:2 8:E5:2 10:G#5:2 12:C#6:4','0:A5:6 6:G#5:2 8:F#5:4 12:E5:2 14:C#5:2'],
  brk:['0:C#5:8 8:F#5:8','0:B4:8 8:G#5:8','0:C#5:8 8:E5:8','0:F#5:16']},
 blocks:[B('Pénombre','brk',.25,{hat:1}),B('Contact','verse',.55,{kick:1,clap:1,hat:1,bass:1}),B('Totalité','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1}),B('Anneau','hook',.9,{kick:1,clap:1,hat:2,bass:1,stab:1}),B('Silence','brk',.3,{}),B('Contact II','verse',.6,{kick:1,clap:1,hat:2,bass:1}),B('Diamant','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1}),B('Couronne','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1,big:1})]},
{id:'neon_perdu',title:'Néon perdu',genre:'Synthwave',bpm:100,style:'wave',swing:0,
 ch:[['A1',[57,60,64,69]],['F1',[53,57,60,65]],['C2',[52,55,60,64]],['G1',[55,59,62,67]]],
 mel:{verse:['0:E5:4 4:C5:2 6:D5:2 8:E5:6','0:C5:4 4:A4:4 8:F5:4 12:E5:4','0:G5:6 6:E5:2 8:C5:8','0:D5:4 4:B4:4 8:G4:4 12:B4:4'],
  hook:['0:A5:3 3:G5:3 6:E5:2 8:C5:2 10:D5:2 12:E5:4','0:F5:3 3:E5:3 6:C5:2 8:A4:4 12:C5:2 14:D5:2','0:E5:3 3:G5:3 6:C6:4 10:B5:2 12:G5:4','0:B5:6 6:A5:2 8:G5:2 10:D5:2 12:E5:2 14:G5:2'],
  brk:['0:A4:8 8:C5:8','0:F5:12 12:E5:4','0:G5:8 8:E5:8','0:D5:14']},
 blocks:[B('Autoroute','verse',.25,{hat:1,arp:1}),B('Vitrines','verse',.55,{kick:1,clap:1,hat:1,bass:1}),B('Néon','hook',1,{kick:1,clap:1,hat:2,bass:1,arp:1,stab:1}),B('Pluie','brk',.3,{arp:1}),B('Néon final','hook',1,{kick:1,clap:1,hat:2,bass:1,arp:1,stab:1,big:1})]},
{id:'abysses',title:'Abysses',genre:'Dubstep',bpm:140,style:'half',swing:0,
 ch:[['F1',[53,56,60,63]],['C#2',[53,56,61,65]],['G#1',[51,56,60,63]],['D#2',[55,58,63,67]]],
 mel:{verse:['0:C5:6 6:F5:2 8:G#5:8','0:F5:6 6:C#5:2 8:F5:4 12:G#5:4','0:D#5:8 8:C5:4 12:D#5:4','0:G5:6 6:F5:2 8:D#5:8'],
  hook:['0:F5:3 3:G#5:3 6:C6:2 10:G#5:2 12:F5:2 14:G5:2','0:G#5:3 3:F5:3 6:C#5:2 10:F5:2 12:G#5:4','0:C6:3 3:G#5:3 6:D#5:2 8:C5:2 12:D#5:2 14:G#5:2','0:A#5:4 4:G5:2 6:D#5:2 10:G5:2 12:A#5:4'],
  brk:['0:G#5:8 8:F5:8','0:C#5:12 12:F5:4','0:D#5:8 8:C5:8','0:G5:14']},
 blocks:[B('Surface','brk',.25,{hat:1}),B('Descente','verse',.5,{kick:1,clap:1,hat:1,arp:1}),B('Abysse','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1}),B('Courant noir','hook',.9,{kick:1,clap:1,hat:2,bass:1,arp:1}),B('Lueurs','brk',.3,{arp:1}),B('Pression','verse',.6,{kick:1,clap:1,hat:2,bass:1}),B('Grand fond','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1,big:1})]},
{id:'petales',title:'Pétales',genre:'Future bass',bpm:150,style:'future',swing:0,
 ch:[['G1',[55,59,62,66]],['A1',[57,61,64,69]],['F#1',[54,57,61,64]],['B1',[54,59,62,66]]],
 mel:{verse:['0:B4:2 2:D5:2 4:F#5:4 8:E5:2 10:D5:2 12:B4:4','0:C#5:2 2:E5:2 4:A5:4 8:F#5:2 10:E5:2 12:C#5:4','0:A4:2 2:C#5:2 4:E5:4 8:F#5:6','0:D5:4 4:F#5:4 8:B4:8'],
  hook:['0:F#5:2 2:A5:2 4:B5:3 7:A5:3 10:F#5:2 12:E5:2 14:D5:2','0:E5:2 2:A5:2 4:C#6:3 7:B5:3 10:A5:2 12:F#5:2 14:E5:2','0:F#5:3 3:A5:3 6:C#6:2 8:A5:2 10:F#5:2 12:E5:4','0:D5:2 2:F#5:2 4:B5:4 8:A5:2 10:F#5:2 12:D6:4'],
  brk:['0:B4:8 8:D5:8','0:E5:8 8:C#5:8','0:A5:12 12:F#5:4','0:D5:14']},
 blocks:[B('Bourgeon','brk',.25,{arp:1}),B('Allée','verse',.5,{kick:1,clap:1,hat:1,bass:1}),B('Élan','verse',.65,{kick:1,clap:1,hat:2,bass:1,arp:1}),B('Floraison','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1}),B('Averse','brk',.3,{hat:1,arp:1}),B('Vent','verse',.6,{kick:1,clap:1,hat:2,bass:1}),B('Pluie de pétales','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1}),B('Plein printemps','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1,arp:1,big:1})]},
{id:'solstice',title:'Solstice',genre:'Trance',bpm:138,style:'trance',swing:0,
 ch:[['E1',[52,55,59,64]],['C2',[52,55,60,64]],['G1',[50,55,59,62]],['D2',[50,54,57,62]]],
 mel:{verse:['0:B4:4 4:E5:4 8:G5:4 12:F#5:4','0:E5:6 6:G5:2 8:C5:8','0:D5:4 4:G5:4 8:B5:4 12:A5:4','0:F#5:6 6:E5:2 8:D5:8'],
  hook:['0:E5:2 2:G5:2 4:B5:2 6:E5:2 8:G5:2 10:B5:2 12:F#5:2 14:G5:2','0:E5:2 2:G5:2 4:C6:3 7:B5:3 10:G5:2 12:E5:4','0:D5:2 2:G5:2 4:B5:2 6:D5:2 8:G5:2 10:B5:2 12:A5:2 14:G5:2','0:F#5:2 2:A5:2 4:D6:3 7:A5:3 10:F#5:2 12:E5:2 14:D5:2'],
  brk:['0:E5:8 8:B4:8','0:G5:8 8:E5:8','0:B5:12 12:A5:4','0:F#5:14']},
 blocks:[B('Avant l’aube','verse',.25,{kick4:1,hat:1}),B('Horizon','verse',.55,{kick:1,clap:1,hat:1,bass:1,arp:1}),B('Zénith','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1}),B('Midi','hook',.9,{kick:1,clap:1,hat:2,bass:1,arp:1}),B('Ombre','brk',.3,{arp:1}),B('Retour','verse',.65,{kick:1,clap:1,hat:2,bass:1,arp:1}),B('Solstice','hook',1,{kick:1,clap:1,hat:2,bass:1,stab:1,arp:1,big:1})]}];
// Motifs des styles ajoutés en 2.0 : grosse caisse, caisse claire, basse [pas, durée, octave], accords
const MOTIFS={wave:{k:i=>i%2?[0,6,8]:[0,8],s:[4,12],b:[0,2,4,6,8,10,12,14].map(x=>[x,2,x%8===6?12:0]),st:[0,6,8,14]},
 half:{k:i=>i%2?[0,3,10]:[0,10],s:[8],b:[[0,3,0],[3,3,0],[6,2,12],[10,2,0],[12,1,12],[13,1,0],[14,2,0]],st:[0,3,6,10,12]},
 future:{k:i=>i%2?[0,6,10]:[0,3,10],s:[4,12],b:[[0,3,0],[3,3,0],[6,4,0],[10,2,12],[12,4,0]],st:[0,3,6,8,11,14]},
 trance:{k:()=>[0,4,8,12],s:[4,12],b:[1,2,3,5,6,7,9,10,11,13,14,15].map(x=>[x,1,x%4===2?12:0]),st:[0,3,6,8,11,14]}};

function song(S){const s16=60/S.bpm/4,bar=s16*16,bars=S.blocks.length*8,total=(bars+2)*bar+1.5,n=total*SR|0;
 const Z=MOTIFS[S.style],T=(b,s)=>b*bar+s*s16+(s%2?S.swing*s16:0);
 const dr=new Bus(n),ba=new Bus(n),pad=new Bus(n),st=new Bus(n),sun=new Bus(n),moon=new Bus(n),kicks=[],ev=[],gates=[],secs=[];
 const K=(t,g=1)=>{hit(dr,kick,t,.62*g);kicks.push(t)};
 S.blocks.forEach((b,bi)=>{const next=S.blocks[bi+1];secs.push({t:bi*8*bar,name:b.n,intensity:b.int});if(next)gates.push(T(bi*8+7,8));
  if(bi){hit(dr,crash,bi*8*bar,b.int>.8?.2:.1);if(b.int>.8)hit(dr,boom,bi*8*bar,.3)}
  if(next&&next.int>=b.int)riser(dr,T(bi*8+6,0),bar*2,next.int>.8?.17:.09);
  for(let i=0;i<8;i++){const B0=bi*8+i,[root,ch]=S.ch[i%4],rt=midi(root),last=i===7&&next,lim=last?8:16,X=x=>x<lim;
   // batterie : silence au passage de la bifurcation, puis roulement
   if(b.kick||(b.kick4&&i>=4))for(const x of Z?Z.k(i):S.style==='dnb'?(i%2?[0,6,10]:[0,10]):[0,4,8,12])if(X(x))K(T(B0,x));
   if(b.clap)for(const x of Z?Z.s:[4,12])if(X(x)){if(S.style==='dnb'||S.style==='half')hit(dr,snr,T(B0,x),.5);else{hit(dr,clap,T(B0,x),.4);hit(dr,snr,T(B0,x),.12)}}
   if(S.style==='dnb'&&b.clap)for(const x of[7,9,15])if(X(x))hit(dr,snr,T(B0,x),.07);
   if(b.hat)for(let x=0;x<16;x++)if(X(x)&&(b.hat>1||x%2===0))hit(dr,hat,T(B0,x),(x%4===2?.2:x%2?.09:.14)*(b.int>.4?1:.7),x%2?.35:-.25);
   if(b.hat>1&&S.style!=='dnb')for(const x of[2,6,10,14])if(X(x))hit(dr,ohat,T(B0,x),.13,.1);
   if(last){[8,10,12,13,14,15].forEach((x,k)=>hit(dr,S.style==='dnb'?snr:clap,T(B0,x),.1+.05*k))}
   // basse
   if(b.bass){const P={house:[[0,2,0],[3,1,0],[6,2,12],[8,2,0],[10,1,12],[11,2,0],[14,2,12]],techno:[2,3,6,7,10,11,14,15].map(x=>[x,1,x%4===3?12:0]),dnb:[[0,5,0],[6,3,0],[10,5,i%2?12:0]]}[S.style]||Z.b;
    if(S.style==='half'||S.style==='future'){for(const[x,l,o]of P)if(X(x))synth(ba,{t:T(B0,x),dur:l*s16*.92,f:mtof(rt+12+o),v:4,det:.25,spread:.5,c0:S.style==='half'?[4200,900,6500,2400][(x+i)%4]:2600,c1:S.style==='half'?260:700,cd:S.style==='half'?.05+.05*(x%3):.18,q:S.style==='half'?4.5:1.2,g:.25,sub:.8,sq:S.style==='half'?.5:0,d:.3,s:.75,r:.05})}
    else for(const[x,l,o]of P)if(X(x))synth(ba,{t:T(B0,x),dur:l*s16*.9,f:mtof(rt+o),v:S.style==='dnb'?4:2,det:S.style==='dnb'?.3:.1,spread:.25,c0:S.style==='dnb'?1500:2200,c1:S.style==='dnb'?500:320,cd:.09,q:1.6,g:.27,sub:.75,d:.3,s:.75,r:.04})}
   // nappes et accords
   for(const m of ch)synth(pad,{t:B0*bar,dur:bar*(last?.5:.98),f:mtof(m),v:5,det:.18,a:b.int>.8?.02:.25,s:1,r:.3,c0:b.int>.8?3600:900,c1:b.int>.8?2600:900+900*(i/8)*(next&&next.int>.8?1.6:.6),cd:.8,q:.7,g:b.int>.8?.068:.085});
   if(b.stab)for(const x of Z?Z.st:S.style==='house'?[0,3,6,11,14]:S.style==='dnb'?[0,6,12]:[0,3,6,9,12])if(X(x))for(const m of ch)synth(st,{t:T(B0,x),dur:s16*1.3,f:mtof(m+12),v:7,det:.2,spread:1,c0:7500,c1:1100,cd:.09,d:.13,s:.25,r:.09,g:.075});
   if(b.arp)for(let x=0;x<16;x++)if(X(x))synth(st,{t:T(B0,x),dur:s16*.6,f:mtof(ch[(x*3)%4]+12+(x%8>5?12:0)),v:2,det:.08,c0:900+2400*b.int,c1:400,cd:.06,d:.08,s:.1,r:.06,g:.06});
   // mélodie (Soleil) et contre-chant (Lune)
   const M=S.mel[b.mel],occ=new Set();for(const w of M[i%M.length].split(' ')){let[x,nn,l]=w.split(':');x=+x;l=+l;if(!X(x))continue;l=Math.min(l,lim-x);occ.add(x);const m=midi(nn),t=T(B0,x);
     ev.push({t,m,len:l,x,bar:B0,int:b.int,p:0});const du=l*s16*.92;
     for(const z of[sun,moon]){if(b.mel==='brk')synth(z,{t,dur:du,f:mtof(m),v:3,det:.09,spread:.5,a:.03,s:.85,r:.25,c0:2400,c1:1800,cd:.3,q:.9,g:.19,vib:.004});
      else synth(z,{t,dur:du,f:mtof(m),v:5,det:.13,spread:.7,c0:7500,c1:2100,cd:.16,d:.22,s:.55,r:.12,q:1.1,sq:.35,g:.2,vib:l>=4?.004:0});
      bell(z,{t,f:mtof(m+12),dur:.35,g:.05})}
     if(b.big)synth(sun,{t,dur:du,f:mtof(m+12),v:3,c0:6000,c1:2500,s:.4,g:.055})}
   for(let x=0;x<16;x+=2)if(X(x)&&!occ.has(x)&&!occ.has(x-1)&&!occ.has(x+1)){const m=ch[(x/2+i)%4]+24,t=T(B0,x);ev.push({t,m,len:1,x,bar:B0,int:b.int,p:1});bell(moon,{t,f:mtof(m),dur:.5,g:.15,pan:x%4?.4:-.4})}
   for(const x of[5,7,13,15])if(X(x)&&!occ.has(x)&&b.int>.8){const m=ch[x%4]+24,t=T(B0,x);ev.push({t,m,len:1,x,bar:B0,int:b.int,p:2});bell(moon,{t,f:mtof(m),dur:.25,g:.08,pan:.6})}
   // percussions jouables côté Soleil en Difficile
   if(b.clap)for(const x of Z?[...new Set([...Z.k(i),...Z.s,6,14])]:[0,4,8,12,6,14])if(X(x))ev.push({t:T(B0,x),m:(Z?Z.s.includes(x):x%8===4)?79:x%4?72:62,len:1,x,bar:B0,int:b.int,p:3});
  }});
 // accord final
 const E=bars*bar,fin=S.ch[3][1];K(E);hit(dr,crash,E,.22);hit(dr,boom,E,.35);for(const m of fin)synth(pad,{t:E,dur:bar*1.2,f:mtof(m),v:7,det:.2,s:.7,d:1,r:bar*.8,c0:5000,c1:600,cd:.7,g:.11});
 const duck=(dep,len)=>{const e=new Float32Array(n).fill(1);for(const t of kicks){const s=t*SR|0,l=len*SR|0;for(let i=0;i<l&&s+i<n;i++)e[s+i]=Math.min(e[s+i],1-dep*(1-i/l)**1.6)}return e};
 const big=duck(S.style==='dnb'?.45:.72,60/S.bpm*.8),sm=duck(.25,.16);
 pad.mul(big);st.mul(sm);ba.mul(S.style==='dnb'?sm:duck(.6,.16));
 const send=new Bus(n).add(pad,.5).add(st,.6);const base=new Bus(n).add(dr).add(ba).add(pad).add(st).add(delay(st,s16*3),.22).add(reverb(send),.9);
 const fx=b=>{const d=delay(b,s16*3);return new Bus(n).add(b).add(d,.3).add(reverb(new Bus(n).add(b,.6).add(d,.3),.86),.9)};
 const A=fx(sun),M2=fx(moon);
 // gain commun : base + mélodie ne doivent pas saturer ; écrêtage doux sur la base
 let rms=0;for(let i=0;i<n;i++)rms+=base.L[i]**2;rms=Math.sqrt(rms/n);const g=.17/rms;let pk=0;
 for(const c of['L','R'])for(let i=0;i<n;i++){base[c][i]=Math.tanh(base[c][i]*g*1.05)*.82;A[c][i]=Math.tanh(A[c][i]*g*1.8)*.62;M2[c][i]=Math.tanh(M2[c][i]*g*1.7)*.62;pk=Math.max(pk,Math.abs(base[c][i]+M2[c][i]),Math.abs(base[c][i]+A[c][i]))}
 const k=.97/Math.max(.97,pk),R=b=>{let q=0;for(let i=0;i<n;i++)q+=(b.L[i]*k)**2;return(10*Math.log10(q/n)).toFixed(1)};
 for(const[nm,b]of[['base',base],['soleil',A],['lune',M2]]){for(const c of['L','R'])for(let i=0;i<n;i++)b[c][i]*=k*Math.min(1,(n-i)/SR);wav(path.join(OUT,'audio',S.id+'_'+nm+'.wav'),b.L,b.R)}
 // ---- partitions, tirées des notes réellement jouées ----
 const inGate=t=>gates.some(q=>t>q-s16*2.5&&t<q+s16*7.9);
 const chart=(gap,maxP,dbl,moonSide,easy)=>{const acc=[];for(const p of maxP)for(const e of ev)if(e.p===p&&!inGate(e.t)&&acc.every(a=>Math.abs(a.t-e.t)>=gap-.004))acc.push(e);acc.sort((a,b)=>a.t-b.t);
  const out=[],busy=[-1,-1,-1,-1];let lane=1,dir=1,pm=null;
  acc.forEach((e,i)=>{if(pm!==null&&e.m!==pm){const up=e.m>pm?1:-1;const j=Math.abs(e.m-pm)>6?2:1;lane+=up*j;if(lane>3||lane<0){lane=((lane%4)+4)%4}}else if(pm!==null&&!easy&&gap<.2)lane=(lane+dir+4)%4;
   pm=e.m;const free=x=>busy[x]<e.t-.0001;let tr=0;while(!free(lane)&&tr++<4)lane=(lane+1)%4;if(!free(lane))return;
   let du=e.p===0&&e.len>=4&&e.len*s16>=.45?e.len*s16*.82:0;const nx=acc[i+1];if(easy&&nx)du=Math.min(du,nx.t-e.t-.18);if(du<.3)du=0;
   out.push([+e.t.toFixed(4),lane,+du.toFixed(4)]);busy[lane]=e.t+du+(du?.12:.06);
   if(dbl&&e.int>.8&&e.p===0&&(e.x===0||(dbl>1&&(e.x===8||e.x===12)))){const l2=(lane+2)%4;if(free(l2)){out.push([+e.t.toFixed(4),l2,0]);busy[l2]=e.t+.06}}dir=-dir});return out};
 const D={facile:{soleil:chart(.42,[0],0,0,1),lune:chart(.33,[0,1],0,1,1)},normal:{soleil:chart(S.style==='dnb'?.3:.24,[0],S.style==='dnb'?0:1),lune:chart(.2,[0,1],1,1)},difficile:{soleil:chart(.17,[0,3],1),lune:chart(.105,[0,1,2],2,1)}};
 const dur=bars*bar+bar*1.5;
 fs.writeFileSync(path.join(OUT,'charts',S.id+'.json'),JSON.stringify({id:S.id,title:S.title,genre:S.genre,bpm:S.bpm,duration:dur,preview:16*bar,gates:gates.map(x=>+x.toFixed(4)),sections:secs,charts:D}));
 console.log(S.title,dur.toFixed(0)+'s','crête',pk.toFixed(2),'RMS',R(base),R(A),R(M2),Object.entries(D).map(([k,v])=>k+' '+v.soleil.length+'/'+v.lune.length+' ('+(v.lune.length/dur).toFixed(1)+' n/s)').join(', '))}

function sfx(){const save=(nm,d,f,rv=0)=>{const b=new Bus(d*SR|0);f(b);let o=b;if(rv)o=new Bus(b.n).add(b).add(reverb(b,.8),rv);let p=0;for(let i=0;i<o.n;i++)p=Math.max(p,Math.abs(o.L[i]),Math.abs(o.R[i]));for(let i=0;i<o.n;i++){const g=.8/p*Math.min(1,(o.n-i)/400);o.L[i]*=g;o.R[i]*=g}wav(path.join(OUT,'audio','sfx_'+nm+'.wav'),o.L,o.R)};
 const clk=(f,br)=>b=>{hit(b,hpf(sample(.1,t=>noise()*Math.exp(-t/.007)),br?4200:2500),0,br?.75:.6);hit(b,sample(.12,t=>Math.sin(TAU*(f*t+3*(1-Math.exp(-t/.008))))*Math.exp(-t/.018)),0,.7);if(br)bell(b,{t:0,f:2637,dur:.05,g:.16,I:.4})};
 save('hit_0',.13,clk(420,0));save('hit_0p',.18,clk(470,1));
 const drm=br=>b=>{hit(b,sample(.17,t=>Math.sin(TAU*(150*t+5*(1-Math.exp(-t/.012))))*Math.exp(-t/.045)),0,.9);hit(b,hpf(sample(.12,t=>noise()*Math.exp(-t/(br?.03:.014))),br?3500:1800),0,br?.6:.35)};
 save('hit_1',.18,drm(0));save('hit_1p',.18,drm(1));
 save('hit_2',.3,b=>bell(b,{t:0,f:1568,dur:.1,g:.3,I:.8,ratio:2}));save('hit_2p',.4,b=>{bell(b,{t:0,f:1568,dur:.12,g:.3,I:1,ratio:2});bell(b,{t:0,f:2349,dur:.16,g:.2,I:.6,ratio:2})});
 save('lacher',.2,b=>hit(b,hpf(sample(.16,t=>noise()*Math.sin(Math.PI*Math.min(1,t/.12))*Math.exp(-t/.05)),3500),0,.6));
 save('miss',.3,b=>hit(b,lpf(sample(.28,t=>Math.sin(TAU*(75*t+2*(1-Math.exp(-t/.04))))*Math.exp(-t/.08)+noise()*.3*Math.exp(-t/.03)),900),0));
 save('move',.15,b=>bell(b,{t:0,f:880,dur:.07,g:.3,I:.6}));save('tick',.15,b=>bell(b,{t:0,f:1320,dur:.08,g:.3,I:1}));
 save('select',1.1,b=>[69,76,81].forEach((m,i)=>bell(b,{t:i*.055,f:mtof(m),dur:.4,g:.3})),.8);
 save('lune',1.5,b=>{[88,83,80,76].forEach((m,i)=>bell(b,{t:i*.05,f:mtof(m),dur:.6,g:.3,pan:i*.3-.5}));hit(b,boom,0,.5)},1);
 save('soleil',1.5,b=>{[69,73,76,81].forEach((m,i)=>bell(b,{t:i*.05,f:mtof(m),dur:.6,g:.3,ratio:2,pan:.5-i*.3}));hit(b,boom,0,.4)},1);
 save('couronne',1.8,b=>{hit(b,crash,0,.3);hit(b,boom,0,.7);[57,64,69,73,76,81].forEach(m=>synth(b,{t:0,dur:.5,f:mtof(m),v:7,det:.2,c0:9000,c1:900,cd:.25,r:.5,g:.16}))},1);
 save('pret',.7,b=>[81,88].forEach((m,i)=>bell(b,{t:i*.08,f:mtof(m),dur:.35,g:.3,ratio:2})),.7);
 save('echec',2,b=>{[57,56,53,45].forEach((m,i)=>synth(b,{t:i*.16,dur:.5,f:mtof(m),v:5,det:.3,c0:2500,c1:300,cd:.3,r:.5,g:.3}));hit(b,boom,.48,.7)},1);
 save('fin',2.6,b=>[57,64,69,73,76,81,88].forEach((m,i)=>bell(b,{t:i*.07,f:mtof(m),dur:1.1,g:.25,ratio:2,pan:i*.2-.6})),1.2);console.log('effets ok')}
process.argv[2]==='sfx'?sfx():song(SONGS[+process.argv[2]]);
