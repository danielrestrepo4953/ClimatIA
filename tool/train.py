"""Python 3, sin dependencias. Ejecutar desde la raíz."""
import json, math, sys, urllib.request
url='https://archive-api.open-meteo.com/v1/archive?latitude=-29.90,-29.95,-30.03,-30.60&longitude=-71.25,-71.34,-70.71,-71.20&start_date=2024-01-01&end_date=2025-12-31&hourly=temperature_2m,relative_humidity_2m,wind_speed_10m&timezone=America%2FSantiago'
data=json.load(open(sys.argv[1]) if len(sys.argv)>1 else urllib.request.urlopen(url))
train,test=[],[]
for place in data:
 h=place['hourly']
 t=h['temperature_2m']
 for i in range(3,len(t)-3):
  hour=int(h['time'][i][11:13])*math.pi/12
  if None in t[i-3:i+4]: continue
  x=[1,t[i],t[i]-t[i-3],h['relative_humidity_2m'][i],h['wind_speed_10m'][i],math.sin(hour),math.cos(hour),math.sin(2*hour),math.cos(2*hour)]
  if None in x: continue
  if h['time'][i+3]<'2025': train.append((x,t[i+3]))
  elif h['time'][i-3]>='2025': test.append((x,t[i+3]))
# Mínimos cuadrados mediante eliminación con pivoteo
n=len(train[0][0])
a=[[sum(x[j]*(x[k] if k<n else y) for x,y in train) for k in range(n+1)] for j in range(n)]
for j in range(n):
 p=max(range(j,n),key=lambda i:abs(a[i][j]))
 a[p],a[j]=a[j],a[p]
 a[j]=[v/a[j][j] for v in a[j]]
 for i in range(n):
  if i!=j:a[i]=[v-a[i][j]*u for v,u in zip(a[i],a[j])]
w=[r[-1] for r in a]
def mae(f):return round(sum(abs(f(x)-y) for x,y in test)/len(test),3)
model=dict(weights=w,train=len(train),test=len(test),mae=mae(lambda x:sum(u*v for u,v in zip(w,x))),baseline=mae(lambda x:x[1]))
print(model)
with open('assets/model.json','w') as out:json.dump(model,out)
