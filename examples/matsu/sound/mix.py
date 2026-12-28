"""「松」の音: 録音素材を加工して 1 本のステレオ音声にする。usage: mix.py SRC OUT geta.(mp3|flac) timeline.json lights.json"""
import numpy as np, subprocess, sys, json
from scipy.signal import butter, sosfilt, fftconvolve, find_peaks
SR=48000; src,out,geta=sys.argv[1:4]; A=json.load(open(sys.argv[4])); LT=json.load(open(sys.argv[5])); TOT=A['end']; A['run']=A['gate']; rng=np.random.default_rng(7)
def load(f,s=0,d=60):
    r=subprocess.run(['ffmpeg','-v','error','-ss',str(s),'-t',str(d),'-i',f'{src}/{f}','-ac','2','-ar',str(SR),'-f','f32le','-'],capture_output=True,check=True).stdout
    return np.frombuffer(r,np.float32).reshape(-1,2).astype(np.float64)
def filt(x,kind,f,o=4): return sosfilt(butter(o,f,kind,fs=SR,output='sos'),x,axis=0)
def speed(x,r):
    n=int(len(x)/r); t=np.arange(n)*r
    return np.stack([np.interp(t,np.arange(len(x)),x[:,c]) for c in (0,1)],1)
def norm(x,db): return x*(10**(db/20)/(np.sqrt((x**2).mean())+1e-9))
def peak(x,db): return x*(10**(db/20)/(np.abs(x).max()+1e-9))
def ir(sec,lp):
    n=int(sec*SR); return filt(rng.normal(0,1,(n,2))*np.exp(-6.9*np.arange(n)/n)[:,None],'low',lp,2)
def verb(x,sec,lp,wet):
    h=ir(sec,lp); h/=np.sqrt((h**2).sum(0)); w=np.stack([fftconvolve(x[:,c],h[:,c]) for c in (0,1)],1)
    y=w*wet; y[:len(x)]+=x*(1-wet); return y
def env(x,pts):
    t=np.arange(len(x))/SR; return x*np.interp(t,[p[0] for p in pts],[p[1] for p in pts])[:,None]
mix=np.zeros((int(TOT*SR),2))
def put(x,t):
    i=int(t*SR); n=min(len(x),len(mix)-i)
    if n>0: mix[i:i+n]+=x[:n]
def sweep(x,a,b,k=24):   # low-pass gliding from a to b Hz
    y=np.zeros_like(x); fs=np.geomspace(a,b,k); pos=np.linspace(0,k-1,len(x))
    for j,f in enumerate(fs): y+=filt(x,'low',f,2)*np.clip(1-np.abs(pos-j),0,1)[:,None]
    return y
cic=filt(load('cicada.wav',1,45),'high',500)
# opening: plain cicadas, then sinking under water as the wind dies
put(env(norm(cic[:int(8.7*SR)],-27),[(0,0),(1.2,1),(8.7,1)]),0)
seg=norm(cic[int(8.7*SR):int(13.4*SR)],-27); put(env(sweep(seg,9000,260),[(0,1),(3.2,.8),(4.7,0)]),A['b'])
# single wind-chime grain: strongest onset of the quiet recording
fb=filt(load('furin-b.wav',5,400),'high',1500); e=np.abs(fb).max(1)[:len(fb)//480*480].reshape(-1,480).max(1)
rise=e[3:-150]/(np.array([e[max(0,i-20):i+1].mean() for i in range(len(e)-153)])+1e-6)
c=np.argsort(-(rise*(e[3:-150]>.25*e.max())))[0]+3; print('chime at',round(5+c*.01,2))
g=fb[max(0,c*480-240):c*480+int(1.4*SR)]; g=env(g,[(0,0),(.004,1),(.25,.45),(1.35,0)])
def chime(r,db,wet=.35,sec=2.5): return peak(verb(speed(g,r),sec,7000,wet),db)
for t,r,db in [(0.02,1,-11),(.42,1.06,-15),(.86,1,-13),(1.28,.94,-17),(2.05,.9,-23)]: put(chime(r,db),A['b']+t)
# run: cicadas fast-forwarded, pulsing, rising into a hard cut
n=A['d']-A['run']; x=speed(cic[int(12*SR):int((12+n*1.7+1)*SR)],1.7)[:int(n*SR)]
t=np.arange(len(x))/SR; x=filt(x,'high',900)*(0.55+0.45*np.sin(2*np.pi*(3.1*t+.06*t*t))**2)[:,None]
R=lambda k:A[k]-A['run']
put(env(norm(x,-25),[(0,.25),(R('side'),.7),(R('bird')-.02,1),(R('bird')+.1,.35),(R('paw2')-.05,.45),(R('paw2'),1),(n-.01,1.5),(n,0)]),A['run'])
bl=A['paw2']-A['bird']; wind=norm(filt(rng.normal(0,1,(int((bl+.4)*SR),2)),'band',[180,900],2),-38); put(env(wind,[(0,0),(.4,1),(bl-.3,1),(bl+.3,0)]),A['bird'])
# steps, from the clog recording
G=filt(load(geta,0,71),'high',180); m=np.abs(filt(G,'band',[300,4000])).max(1); m=m[:len(m)//480*480].reshape(-1,480).max(1)
p,_=find_peaks(m,height=np.median(m)*5,distance=30); p=p[(p>5)&(p<len(m)-45)]
p=sorted(p,key=lambda i:-m[i]/(m[i+12:i+30].mean()+m[i-5:i-2].mean()+1e-6))[:6]; print('steps at',[round(i*.01,2) for i in p])
hits=[env(G[i*480-300:i*480+int(.3*SR)],[(0,0),(.003,1),(.09,.7),(.3,0)]) for i in p]
hits=[peak(h,0) for h in hits]
# paws: the same wood, dulled and tiny
def paws(t0,dur,gap,db):
    t=t0; k=0
    while t<t0+dur:
        put(peak(filt(speed(hits[k%len(hits)],1.6),'low',700,2),db+rng.normal(0,1.5)),t); t+=gap*(.55 if k%2 else 1.45)*rng.normal(1,.05); k+=1
paws(5.75,1.5,.24,-32); paws(A['gate']+.2,1.4,.12,-23); paws(A['side'],A['bird']-A['side']-.1,.085,-18); paws(A['paw2'],A['stairs']-A['paw2'],.085,-18); paws(A['stairs'],2,.12,-23)
# hush after the hard cut, then half-speed cicadas like a distant bell
x=speed(cic[int(20*SR):int(28*SR)],.5); x=verb(filt(x,'low',2200),4,1500,.75)
put(env(norm(x,-31),[(0,0),(3,1),(7,.8),(12.5,0),(30,0)]),A['e']-.6)
cri=filt(load('crickets.wav',5,40),'high',1200)
put(env(norm(cri[:int(20*SR)],-33),[(0,0),(5,.15),(11,1),(14,.9),(15.5,.4),(19.75,.22),(19.85,0)]),A['e'])
sc=[1,.89,1.19,.75,1.33,1,1.5,1.19,1.78,1.5,2]
for k,l in enumerate(LT): put(chime(sc[k%len(sc)]*.5,-20-k*.6,.8,4)*np.array([1.25-l['x']*.8,.6+l['x']*.8]),A['e']+l['t'])
# geta: far and dull -> near and dry; one last step after the ears turn, then nothing
T=[-1.6,-.92,-.25,.42,1.1,1.76,2.45,3.12,3.8,4.55]
for k,t in enumerate(T):
    q=k/(len(T)-1); h=filt(hits[k%len(hits)],'low',500*(9000/500)**q,2)
    h=peak(verb(h,2.2,1200+4000*q,.85-.6*q),-19+16*q+(1 if k%2 else 0)); pan=.35*(1-q); h=h*np.array([1-pan,1+pan]); put(h,A['f']+t)
# home
put(env(norm(filt(cri[int(20*SR):int(26*SR)],'low',4200),-36),[(0,0),(1,1),(4.6,1),(6,0)]),A['g'])
put(chime(.5,-17,.6,4),A['g']+1.0); put(chime(.75,-24,.6,4),A['g']+1.55)
fade=int(.8*SR); mix[-fade:]*=np.linspace(1,0,fade)[:,None]
mix=np.tanh(mix*1.9)/1.05; mix*=min(1,.84/np.abs(mix).max())
subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(SR),'-ac','2','-i','-','-c:a','pcm_s16le',out],input=mix.astype(np.float32).tobytes(),check=True)
