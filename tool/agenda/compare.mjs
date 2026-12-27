// Ejecutar con @huggingface/transformers y el modelo local en models/Xenova/.
import {pipeline,env} from '@huggingface/transformers';
import fs from 'node:fs';
env.localModelPath='./models/'; env.allowRemoteModels=false;
const pipe=await pipeline('feature-extraction','Xenova/paraphrase-multilingual-MiniLM-L12-v2',{dtype:'q8',session_options:{intraOpNumThreads:2}});
const data=Object.values(JSON.parse(fs.readFileSync(process.argv[2])));
async function vector(s){return (await pipe(s,{pooling:'mean',normalize:true})).tolist()[0]}
function unit(v){const norm=Math.hypot(...v);return v.map(x=>x/norm)}
const centers=[];
for (const [train] of data){
 let v=Array(384).fill(0);
 for(const s of train.split('|')){const x=await vector(s);v=v.map((a,i)=>a+x[i])}
 centers.push(unit(v));
}
let hits=0,total=0;
for (const [i,[,test]] of data.entries())for(const s of test.split('|')){
 const x=await vector(s);
 const scores=centers.map(c=>c.reduce((a,b,k)=>a+b*x[k],0));
 if(scores.indexOf(Math.max(...scores))===i)hits++;else console.log(s);
 total++;
}
console.log({hits,total});
