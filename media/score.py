import numpy as np
from scipy.signal import butter,sosfilt,fftconvolve
from scipy.io import wavfile
import json,subprocess
R=48000
n=24*R
t=np.arange(n)/R
rng=np.random.default_rng(776)
P=2*np.pi
mix=np.zeros((2,n))
air=np.zeros_like(mix)
def s(x):
    v=np.clip(x,0,1)
    return v*v*(3-2*v)
def noise(x,lo,hi):
    a=sosfilt(butter(2,[lo,hi],fs=R,btype='bandpass',output='sos'),rng.normal(size=len(x)))
    return a/np.std(a)
def put(at,a,pan=0,send=.3):
    k=int(round(at*R))
    e=min(k+len(a),n)
    b=np.sqrt([[1-pan],[1+pan]])*a[:e-k]
    mix[:,k:e]+=b
    air[:,k:e]+=b*send
def clk(at,pitch,pan,level=1):
    x=t[:int(.6*R)]
    a=noise(x,1300,11000)*np.exp(-x*560)*.29
    for f,l,d in [(1,.21,38),(2.71,.13,53),(3.93,.068,79),(.5,.11,20)]:
        a+=l*np.sin(P*pitch*f*x)*np.exp(-x*d)
    put(at,a*level*s(x*9500),pan,.65)
def impact(at,level,base):
    x=t[:int(2.65*R)]
    f=base*x+2.6*(1-np.exp(-x*51))+1.1*(1-np.exp(-x*200))
    a=np.tanh(1.55*np.sin(P*f)+.35*np.sin(P*f*2.006))*np.exp(-x*3.5)
    a+=noise(x,72,360)*.35*np.exp(-x*12)+noise(x,300,6000)*.155*np.exp(-x*60)
    a+=.22*np.sin(P*base*1.498*x)*np.exp(-x*2.5)
    put(at,level*a*s(x*550),0,.36)
    for side in [-1,1]:
        put(at,noise(x,150,1600)*level*.09*np.exp(-x*4.9)*s(x*200),side*.92,.7)
def swell(end,dur,level):
    x=t[:round(dur*R)]
    for side in [-1,1]:
        a=noise(x,130,1100)*.6+noise(x,1200,6800)*.18
        a+=np.sin(P*(x*78+22*x*x/dur))
        put(end-dur,a*s(x/dur)**3*s((dur-x)*27)*level,side*.78,.22)
env=np.interp(t,[0,.7,2.85,3.2,4,7.6,8,11.9,12.2,13.8,14.1,15.5,15.6,17,20.3,20.4,22.3,23.5],[0,.29,.21,.12,.33,.22,.25,.36,0,.09,.04,.23,.07,.3,.26,.19,.28,0])
p=P*55*t+.14*np.sin(3*t)
put(0,env*(np.sin(p)+.28*np.sin(2*p+.5)+.11*np.sin(3*p+.3)+.07*np.sin(5*p+np.sin(t))),0,.065)
for a,b,ch,vol in [(0,3.65,[110,164.81,246.94,329.63],.062),(3.16,8.2,[110,130.81,196,329.63],.07),(7.8,12.26,[110,164.81,246.94,261.63],.055),(12.2,15.68,[82.41,123.47,164.81],.051),(15.6,21.3,[87.31,130.81,164.81,220,329.63],.072),(19.75,23.48,[110,164.81,196,261.63,493.88],.091)]:
    x=t[:int((b-a)*R)]
    w=s(x/(1.25 if a!=19.75 else .89))*s((b-a-x)/(.97 if a!=7.8 else .35))
    for side in [-1,1]:
        v=np.zeros_like(x)
        for j,f in enumerate(ch):
            phase=P*f*x*(1+side*.0013)+np.sin(2.3*x+j*1.7)*.12+j*1.27
            v+=(np.sin(phase)+.24*np.sin(phase*2)+.12*np.sin(phase*3)+.07*np.sin(phase*5))*(1-.12*j)
        put(a,vol*v*w,side*.93,.64)
for a,d,v in [(.66,.66,.07),(3.2,.67,.08),(7.8,.49,.055),(12.2,1.34,.14),(14.1,.31,.082),(15.6,.78,.11),(20.4,.9,.088)]:
    swell(a,d,v)
for a,l,f in [(.24,.48,55),(3.2,.65,55),(7.8,.41,55),(12.2,1.08,43.65),(14.1,.73,55),(15.6,1.04,41.2),(20.4,.58,55)]:
    impact(a,l,f)
for k,a in enumerate([.26,.63,3.2,3.56,3.81,4.06,7.8,8.09,8.32,8.55,8.78,12.2,14.1,15.6,15.77,15.94,16.11,20.4,21.06]):
    clk(a,[1320,988,1174.66,1568][k%4],(-1)**k*.45,.78 if a not in [8.09,8.32,8.55,8.78] else .48)
for i in range(2):
    x=t[:int(2.9*R)]
    ir=(noise(x,240,6300)+1.4*noise(x,160,1200))*s((x-.017)*22)*np.exp(-x*2.86)
    ir*=.36/np.linalg.norm(ir)
    mix[i]+=fftconvolve(ir,.7*air[i]+.3*air[1-i])[:n]
    mix[i]+=.064*np.roll(air[1-i],int((.237+i*.036)*R))
mix=sosfilt(butter(2,29,fs=R,btype='highpass',output='sos'),mix)
mix=.85*np.tanh(mix*1.95)*s(t*4)*s((23.6-t)/.77)
wavfile.write('mix.wav',R,mix.T.astype('float32'))
args=['ffmpeg','-y','-hide_banner','-i','mix.wav','-af']
f='loudnorm=I=-14:LRA=9:TP=-1.8:print_format=json'
proc=subprocess.run(args+[f,'-f','null','-'],capture_output=True,text=True)
z=json.JSONDecoder().raw_decode(proc.stderr[proc.stderr.rindex('{'):])[0]
print(z)
second=f+':measured_I={input_i}:measured_LRA={input_lra}:measured_TP={input_tp}:measured_thresh={input_thresh}:offset={target_offset}:linear=true'.format(**z)
subprocess.run(args+[second,'-ar','48000','-c:a','pcm_s24le','score.wav'],check=True)
