#!/usr/bin/env python3
import sys
from PIL import Image
# usage: xray_stats.py a.png b.png x0 y0 x1 y1  -> mean colour per image over rect + mean/max abs diff, share of pixels differing > 16
a,b=[Image.open(p).convert('RGB') for p in sys.argv[1:3]]
r=tuple(map(int,sys.argv[3:7]))
a=a.crop(r);b=b.crop(r)
n=a.width*a.height
pa=list(a.get_flattened_data()) if hasattr(a,"get_flattened_data") else list(a.getdata());pb=list(b.get_flattened_data()) if hasattr(b,"get_flattened_data") else list(b.getdata())
mean=lambda p:[round(sum(c[i] for c in p)/n,1) for i in range(3)]
d=[max(abs(x-y) for x,y in zip(u,v)) for u,v in zip(pa,pb)]
print("mean A",mean(pa),"mean B",mean(pb),"meanabs",round(sum(d)/n,2),"max",max(d),"frac>16",round(sum(1 for x in d if x>16)/n,4))
