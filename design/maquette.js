// Maquettes FigCraft du menu d'ÉCLIPSE. `node design/maquette.js > appels.json`, puis envoyer ces appels au serveur MCP.
const D="#FF7A3D",INK="#1A0B12",N="#0B0D1A",CR="#FFF1DF",MO="#5FE6D2",OR="#FFC857";
const T=(t,x,y,s,c,al="LEFT",w=0,b=700)=>({type:"text",text:t,x:al==="LEFT"?x:al==="CENTER"?x-600:x-900,y:y-s*.98,width:al==="LEFT"?(w||900):al==="CENTER"?1200:900,props:{fontFamily:"Bahnschrift",fontSize:s,fontWeight:b,fill:c,textAlign:al.toLowerCase()}});
const V=(d,fill,st,sw)=>{return{type:"vector",path:d,x:0,y:0,props:{...(fill?{fill}:{fill:"none"}),...(st?{stroke:st,strokeWeight:sw}:{})}}};
const R=(x,y,w,h,c,o=1)=>({type:"rectangle",x,y,width:w,height:h,props:{fill:c,opacity:o}});
const E=(x,y,r,c,st,sw,o=1)=>({type:"ellipse",x:x-r,y:y-r,width:2*r,height:2*r,props:{fill:c||"none",opacity:o,...(st?{stroke:st,strokeWeight:sw}:{})}});
const clip=(x,w,k,f="none")=>({type:"frame",x,y:0,width:w,height:1080,props:{fill:f,clip:true},children:k});
const pt=(cx,cy,r,a)=>[(cx+r*Math.sin(a)).toFixed(1),(cy-r*Math.cos(a)).toFixed(1)];
const poly=p=>"M"+p.map(q=>q.join(" ")).join("L")+"Z";
// partie éclairée : demi-disque droit, terminateur elliptique k (-1 tout éclairé, 1 éclipse totale)
const lit=(cx,cy,r,k)=>{const p=[];for(let i=0;i<=40;i++)p.push(pt(cx,cy,r,Math.PI*i/40));for(let i=40;i>=0;i--){const a=Math.PI*i/40;p.push([(cx+k*r*Math.sin(a)).toFixed(1),(cy-r*Math.cos(a)).toFixed(1)])}return poly(p)};
const both=f=>[clip(0,960,f(INK,0)),clip(960,960,f(CR,-960).map(n=>shift(n,-960)))];
const shift=(n,d)=>({...n,x:(n.x||0)+d});
const rays=(cx,cy,r,seed)=>{const o=[];for(let i=0;i<96;i++){const a=(i+.5)/96*2*Math.PI,v=Math.abs(Math.sin(i*1.7+seed)*Math.cos(i*.53))*Math.pow(Math.abs(Math.cos(a/2)),.4);const l=8+74*v*v,w=.017;o.push(poly([pt(cx,cy,r,a-w),pt(cx,cy,r+l,a-w),pt(cx,cy,r+l,a+w),pt(cx,cy,r,a+w)]))}return o.join("")};
const disc=(cx,cy,r,k,s)=>[...both(c=>[V(rays(cx,cy,r+30,s),c===INK?INK:MO)]),E(cx,cy,r,INK),V(lit(cx,cy,r,k),CR),E(cx,cy,r,null,CR,3)];
const stars=()=>{const o=[];let h=7;const q=()=>(h=(h*16807)%2147483647)/2147483647;for(let i=0;i<90;i++)o.push(E(970+q()*940,q()*1080,.8+q()*1.6,CR,null,0,.2+.6*q()));return o};
const base=()=>[R(0,0,960,1080,D),R(960,0,960,1080,N),...stars()];
const logo=()=>[T("É",90,120,60,INK),V(lit(150,99,23,.55).replace(/M/,"M"),INK),T("LIPSE",186,120,60,INK)];
const menu={type:"frame",name:"Menu",x:0,y:0,width:1920,height:1080,props:{fill:N,clip:true},children:[...base(),...disc(960,400,220,.1,1),
 T("É",90,120,60,INK),T("CLIPSE",128,120,60,INK),
 ...["Heure dorée","Marée de minuit","Totalité","Freedom Dive","Blue Zenith","Galaxy Collapse"].flatMap((s,i)=>i===0?[E(104,258,12,INK),T(s,136,272,42,INK)]:[T(s,136,272+i*62,36,INK+"B0","LEFT",460,400)]),
 T("10 morceaux, par titre",136,690,24,INK+"B0","LEFT",500,400),
 ...[["Facile","0,8"],["Normal","1,4"],["Difficile","1,9"]].flatMap(([a,b],i)=>[T(a,1340,272+i*74,i===1?54:40,i===1?MO:CR+"A0","LEFT",400,i===1?700:400),T("★ "+b,1830,272+i*74,i===1?40:30,i===1?MO:CR+"A0","RIGHT",0,i===1?700:400)]),
 R(1340,470,490,2,CR,.25),T("Record",1340,530,28,CR+"B0","LEFT",300,400),T("412 300",1830,534,44,CR,"RIGHT"),T("Rang A, 93,40 %",1830,576,26,CR+"B0","RIGHT",0,400),T("164 notes, 3,2 par seconde",1340,626,26,CR+"B0","LEFT",500,400),T("DT  HR   ×1,44",1340,690,34,OR),
 ...both(c=>[T("Heure dorée",960,850,170,c,"CENTER"),T("French house, 112 BPM, 1:28",960,912,30,c,"CENTER",0,400)]),
 T("F chercher     T trier     I importer",90,1020,26,INK,"LEFT",800,400),T("M modificateurs     Tab réglages     Entrée jouer",1830,1020,26,CR,"RIGHT",0,400)]};
const med=(x,y,r,on,day,g)=>{const c=day?INK:CR,b=day?D:N;return[E(x,y,r,on?c:null,c,3),...g(x,y,r*.55,on?b:c,on?c:b)]};
const G={EZ:(x,y,r,c)=>[E(x,y,r,c)],NF:(x,y,r,c)=>[E(x,y-r*.25,r*.6,c),V(`M${x-r} ${y+r*.35}Q${x} ${y+r*1.35} ${x+r} ${y+r*.35}`,null,c,5)],AT:(x,y,r,c)=>[V(`M${x-r*.6} ${y-r*.8}L${x+r*.9} ${y}L${x-r*.6} ${y+r*.8}Z`,c)],PR:(x,y,r,c)=>[E(x,y,r*.8,null,c,5),E(x+r*.8,y,r*.3,c)],
 HR:(x,y,r,c)=>[E(x,y,r*.35,c),...[0,1,2,3].map(i=>{const p=pt(x,y,r*.65,i*Math.PI/2),q=pt(x,y,r*1.15,i*Math.PI/2);return V(`M${p.join(" ")}L${q.join(" ")}`,null,c,5)})],HD:(x,y,r,c)=>[0,1,2,3].map(i=>R(x-r*.8,y-r+i*r*.55,r*1.6,r*(.42-.11*i),c)),FI:(x,y,r,c)=>[0,1,2,3].map(i=>R(x-r*.8,y+r*.6-i*r*.55,r*1.6,r*(.42-.11*i),c)),FL:(x,y,r,c)=>[V(`M${x} ${y-r}L${x+r} ${y+r*.8}L${x-r} ${y+r*.8}Z`,c)],SD:(x,y,r,c)=>[E(x,y,r,c),V(`M${x+r*.2} ${y-r*1.1}L${x-r*.2} ${y-r*.1}L${x+r*.25} ${y+r*.1}L${x-r*.15} ${y+r*1.1}`,null,"#FF4D5E",6)],
 MR:(x,y,r,c)=>[V(lit(x+4,y,r,0),c),V(lit(-(0),0,r,0),c)].slice(0,1),RD:(x,y,r,c)=>[[-.6,-.5],[.5,-.7],[-.1,.1],[.65,.55],[-.6,.7]].map(([a,b])=>E(x+a*r,y+b*r,r*.24,c))};
const line=(id,nm,ds,mu,x,y,day,on)=>[...med(x+44,y,44,on,day,G[id]),T(nm,x+112,y+2,38,day?INK:CR),T(ds,x+112,y+36,23,(day?INK:CR)+"C0","LEFT",430,400),...(mu?[T(mu,x+500,y+2,32,day?INK:(on?OR:CR),"RIGHT")]:[])];
const cy=330,r=160;const dial=c=>{const o=[];for(let i=0;i<=16;i++){const a=(-120+15*i)*Math.PI/180;o.push(V(`M${pt(960,cy,r+62,a).join(" ")}L${pt(960,cy,r+(i%2?74:84),a).join(" ")}`,null,c,i%2?2:4))}return o};
const pa=120*Math.PI/180,pp=pt(960,cy,r+73,pa).map(Number);
const mods={type:"frame",name:"Modificateurs",x:0,y:1160,width:1920,height:1080,props:{fill:N,clip:true},children:[...base(),...disc(960,cy,r,.62,3),...both(c=>dial(c)),E(pp[0],pp[1],17,OR),
 T("0,70",716,470,26,INK,"LEFT",100,400),T("1,50  DT",1190,476,30,OR),
 T("Soleil",90,150,84,INK),T("Allège la partie, baisse le score",92,194,26,INK+"C0","LEFT",600,400),T("Lune",1330,150,84,CR),T("Corse la partie, monte le score",1332,194,26,CR+"C0","LEFT",600,400),
 ...line("EZ","Facile","Frappes plus larges, dégâts ÷2","×0,5",90,300,true,false),...line("NF","Sans échec","Impossible de perdre","×0,5",90,430,true,false),...line("AT","Démo","Le jeu joue seul, sans score","",90,560,true,false),...line("PR","Entraînement","‹ Morceau entier ›","",90,690,true,false),
 ...line("HR","Hard Rock","Frappes 30 % plus strictes","×1,15",1330,300,false,true),...line("HD","Caché","Les notes s’effacent","×1,1",1330,430,false,true),...line("FI","Apparition","Les notes surgissent tard","×1,1",1330,560,false,false),...line("FL","Lampe","Seul le bas est éclairé","×1,2",1330,690,false,false),...line("SD","Mort subite","Une erreur et c’est fini","",1330,820,false,false),
 ...both(c=>[T("×1,58",960,740,170,c,"CENTER"),T("multiplicateur de score",960,790,28,c,"CENTER",0,400)]),
 ...med(830,880,38,false,true,G.MR),...med(1090,880,38,false,false,G.RD),T("Miroir",830,956,30,INK,"CENTER"),T("Aléatoire",1090,956,30,CR,"CENTER"),
 T("Flèches choisir     Entrée activer",90,1030,26,INK,"LEFT",700,400),T("M retour",1830,1030,26,CR,"RIGHT",0,400)]};
console.log(JSON.stringify([{name:"run_command",arguments:{command:"page.setBackground",params:{color:"#2A2A2E"}}},{name:"create_node",arguments:{...menu,fields:["name"]}},{name:"create_node",arguments:{...mods,fields:["name"]}},{name:"screenshot",arguments:{ids:["$M"],maxSize:1400}},{name:"screenshot",arguments:{ids:["$O"],maxSize:1400}}]));
