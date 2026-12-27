"""Centroides TF-IDF de palabras y trigramas en español. Ejecutar desde raíz."""
import json, math, re, collections, pathlib
source=json.loads(pathlib.Path('tool/agenda/corpus.json').read_text())
def terms(s):
    words=re.findall('[a-zñ0-9]+',s.lower().translate(str.maketrans('áéíóú','aeiou')))
    return {k for w in words if len(w)>2 and w not in ['por','del','los','las','con','para','una','salir','hacer'] for k in [w]+['#'+w[i:i+3] for i in range(len(w)-2)]}
train=[(k,terms(s)) for k,(a,b) in source.items() for s in a.split('|')]
freq=collections.Counter(t for k,x in train for t in x)
idf={t:round((math.log((len(train)+1)/(n+1))+1)*(0.42 if t.startswith('#') else 1),6) for t,n in sorted(freq.items())}
def vec(x):
    norm=math.sqrt(sum(idf.get(t,0)**2 for t in x)) or 1
    return {t:idf[t]/norm for t in sorted(x) if t in idf}
centers={}
for name in source:
    c=collections.Counter()
    for k,x in train:
        if k==name:c.update(vec(x))
    scale=math.sqrt(sum(v*v for v in c.values()))
    centers[name]={t:round(v/scale,6) for t,v in c.items()}
hits=0
for k,(_,b) in source.items():
    for s in b.split('|'):
        x=vec(terms(s))
        scores={cat:sum(c.get(t,0)*z for t,z in x.items()) for cat,c in centers.items()}
        pred=max(scores,key=scores.get) if max(scores.values())>=.07 else 'Sin clasificar'
        if pred==k:hits+=1
        else:print(s,pred)
print(len(train),'examples',hits,'/42')
pathlib.Path('assets/activity.json').write_text(json.dumps(dict(idf=idf,centers=centers),ensure_ascii=False))
