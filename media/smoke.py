import numpy as np
from scipy.ndimage import map_coordinates
rng=np.random.default_rng(177)
h,w=1600,2560
y,x=np.mgrid[:h,:w].astype('f')
def fbm(x,y,r,n,p):
    z=np.zeros_like(x)
    for i in range(n):
        grid=rng.normal(size=(128,128)).astype('f')
        z+=p**i*map_coordinates(grid,[(.85*y-.52*x)/r,(.52*y+.85*x)/r],mode='grid-wrap',order=3 if i<5 else 1)
        r/=2.07
    return z
for j in range(2):
    a=fbm(x*.84,y,283,7,.48)
    b=fbm(x,y,358,7,.48)
    c=fbm(x+75*a,y+84*b,212,7,.51)
    d=fbm(x+49*b,y+53*a,188,7,.47)
    e=fbm(x+86*c+62*a,y+74*d+84*b,162,7,.55)
    value=np.maximum(0,.41+.155*e+.121*c+.098*d+.05*b)**2
    value+=.15*np.exp(-abs(c*.65+d*.35+e*.32)*6)
    np.clip(value,0,1.6).astype('f').tofile('cloud%d.bin'%j)
