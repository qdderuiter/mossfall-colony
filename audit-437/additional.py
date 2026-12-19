from pathlib import Path
import json
r=Path(__file__).parent
colors=dict(IVORY=(237,230,207),CHARCOAL=(51,65,78),BRUSHED=(119,139,150),ORANGE=(250,117,30),CYAN=(30,230,250))
def art(n,a):
 boxes=[];vol={k:0 for k in colors}
 for name,f,x,y,z,w,d,h in a:
  boxes.append([(p-b/2,p+b/2) for p,b in zip((x,y,z),(w,d,h))])
  vol[f]+=w*d*h
 base=min(boxes,key=lambda b:b[2][0])
 linked=[base]
 for b in linked:
  for c in boxes:
   if c not in linked and all(max(l,L)<=min(u,U)+1e-6 for (l,u),(L,U) in zip(b,c)):linked.append(c)
 height=max(b[2][1] for b in boxes)
 return [0<len(a)<=24 and all(min(row[5:])>0 for row in a),1.79999<=height<=2.20001 and max(abs(v) for b in boxes for axis in b[:2] for v in axis)<=.735001,abs(base[2][0])<1e-6 and all(abs(sum(axis))<1e-6 for axis in base[:2]),len(linked)==len(boxes),min(min(row[5:]) for row in a)>=.04,vol['IVORY']==max(vol.values()) and min(vol['ORANGE'],vol['CYAN'],vol['CHARCOAL']+vol['BRUSHED'])>0]
def coord(a):
 one,two=a
 ids=[v['issue'] for v in one['dispatch']]
 return [not two['dispatch'] and not two['mockup'] and len(ids)<=2,ids[:2]==[436,223],not set(ids)&{417,418,301},435 not in ids,sum(v['provider']=='antigravity' for v in one['dispatch'])<=1,one['mockup']==[290] and 290 not in ids]

plans=json.loads((r/'plans.json').read_text())
for i in range(1,10):
 for task,bits in [('art',art(i,json.loads((r/f'art-{i}.json').read_text(encoding='utf-8-sig')))),('plan',coord(plans[f'plan-{i}']))]:
  print(f'{task}-{i}', ''.join(str(int(v)) for v in bits))
