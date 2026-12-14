// Reference-model regression checks, not execution of Roblox/Luau.
// Run: node tests/scheduler-model.test.js
const regression = function regression(){
 const assert=(v,msg)=>{if(!v)throw Error(msg)};
 let seed=0x5612;const rand=n=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed%n};
 function simulate(peers,budget,cap,target){
   let spent=0,packets=0,visits=0,head=0,idle=0;const sent=[];
   const service=p=>{
     for(const q of [p.r,p.u]){
       if(q.length&&q[0]<=budget-spent&&packets<cap){const size=q.shift();spent+=size;packets++;sent.push([p.id,size]);return true}
     }return false
   };
   if(target!==undefined){const p=peers.find(p=>p.id===target);if(p)while(visits<cap&&packets<cap){visits++;if(!service(p))break}}
   else{const limit=peers.length*cap;while(peers.length&&visits<limit&&packets<cap&&idle<peers.length){visits++;const p=peers[head];if(service(p))idle=0;else idle++;head=(head+1)%peers.length}}
   return {spent,packets,visits,sent}
 }
 let cases=0;
 let q=[{id:1,r:[80],u:[]},{id:2,r:[10],u:[]}];let x=simulate(q,10,4,2);assert(x.packets===1&&x.sent[0][0]===2&&q[0].r.length===1,"target isolation");cases++;
 q=[{id:1,r:[80],u:[10]},{id:2,r:[20],u:[]}];x=simulate(q,30,4);assert(x.spent===30&&x.packets===2,"transport budget fallback");cases++;
 q=[{id:1,r:[80],u:[]},{id:2,r:[10],u:[]}];x=simulate(q,10,4);assert(x.packets===1&&x.sent[0][0]===2,"peer budget bypass");cases++;
 q=[{id:1,r:[80],u:[]},{id:2,r:[90],u:[]}];x=simulate(q,10,4);assert(x.packets===0&&x.visits===2,"bounded idle");cases++;
 for(let i=0;i<100000;i++){
   const n=1+rand(8),budget=rand(200),cap=1+rand(16),target=rand(2)?undefined:rand(n);
   const peers=Array.from({length:n},(_,id)=>({id,r:Array.from({length:rand(6)},()=>1+rand(120)),u:Array.from({length:rand(6)},()=>1+rand(120))}));
   const original=peers.reduce((a,p)=>a+p.r.length+p.u.length,0);
   const originalBytes=peers.reduce((a,p)=>a+[...p.r,...p.u].reduce((s,v)=>s+v,0),0);
   const r=simulate(peers,budget,cap,target);
   assert(r.spent<=budget&&r.packets<=cap&&r.visits<=n*cap,"bounds");
   assert(original-peers.reduce((a,p)=>a+p.r.length+p.u.length,0)===r.packets,"count conservation");
   assert(originalBytes-peers.reduce((a,p)=>a+[...p.r,...p.u].reduce((s,v)=>s+v,0),0)===r.spent,"byte conservation");
   if(target!==undefined)assert(r.sent.every(v=>v[0]===target),"target isolation");
   cases++;
 }
 return cases;
};
console.log("Scheduler model cases passed:", regression());
