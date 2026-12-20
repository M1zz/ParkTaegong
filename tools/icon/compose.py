# Puts the lure that main.swift rendered on the sea: compose.py <folder with lure.png>, writes AppIcon.png there
import sys
from PIL import Image,ImageFilter,ImageEnhance
import numpy as np
S=sys.argv[1]+'/'
n=2048; l=Image.open(S+'lure.png').convert('RGBA'); l=l.crop(l.getbbox())
w=int(n*.80); l=l.resize((w,int(l.height*w/l.width)),Image.LANCZOS)
a=l.split()[3]; c=ImageEnhance.Color(l.convert('RGB')).enhance(1.25); c.putalpha(a)
f=Image.new('RGBA',(n,n)); f.paste(c,((n-w)//2,(n-l.height)//2)); l=f
y,x=np.mgrid[0:n,0:n]/n; t=y[...,None]
g=np.array([24,128,168.])*(1-t)+np.array([4,40,82.])*t
k=np.clip(1-np.hypot(x-.33,y-.28)/.5,0,1)[...,None]**1.6
g=g*(1-k*.8)+np.array([96,214,228.])*k*.8
bg=Image.fromarray(g.clip(0,255).astype('uint8')).convert('RGBA')
m=Image.new('L',(n,n)); m.paste(l.split()[3],(30,70)); m=m.filter(ImageFilter.GaussianBlur(42)).point(lambda v:int(v*.5)); sh=Image.new('RGBA',(n,n),(0,20,45,0)); sh.putalpha(m)
o=Image.alpha_composite(Image.alpha_composite(bg,sh),l).convert('RGB').resize((1024,1024),Image.LANCZOS); o.save(S+'AppIcon.png')
