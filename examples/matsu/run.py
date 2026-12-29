"""横走りの見せ方を作る。同じ形の走りが続くと作り物に見えるので、背景を流し、手前に柱を横切らせ、カメラを揺らす。
usage: run.py 素材.mp4 出力.mp4
素材の 26〜55 コマを使う（猫の全身が入り、石垣がすぐ脇を流れる所）。撮り直したら START と、猫を避けるマスク M を合わせる"""
import subprocess as sp, sys, numpy as np
from scipy.ndimage import uniform_filter1d as box, gaussian_filter1d as gauss, map_coordinates
W,H=864,480; START,N=26,30
POSTS=[(3,150),(13,110),(23,170)]   # 柱が現れるコマ、幅
STEP=250                            # 柱が 1 コマに動く画素。ぼけの幅 124 はその半分（シャッター半開）
src,out=sys.argv[1:3]
b=sp.run(['ffmpeg','-nostdin','-v','error','-i',src,'-vf',f'trim=start_frame={START}:end_frame={START+N},setpts=PTS-STARTPTS,colorbalance=rm=.02:gm=.01:bm=-.05:bh=-.04','-f','rawvideo','-pix_fmt','rgb24','-'],capture_output=True,check=True).stdout
v=np.frombuffer(b,np.uint8).reshape(-1,H,W,3).astype(np.float32); assert len(v)==N,len(v)
y,x=np.mgrid[0:H,0:W].astype(np.float32)
def ramp(a,b,t): t=np.clip((t-a)/(b-a),0,1); return t*t*(3-2*t)
M=np.maximum(ramp(510,640,x),1-ramp(110,200,y))[...,None]   # 猫のいる左下は 0、右と上ほど流す
shake=gauss(np.random.default_rng(3).normal(0,1,(N+8,2)),1.0,axis=0)[4:4+N]*[3,7]
res=[]
for i,f in enumerate(v):
    f=f*(1-M)+box(box(f,31,axis=1,mode='nearest'),21,axis=1,mode='nearest')*M
    for t0,w in POSTS:
        a=np.clip((w/2+62-np.abs(x[0]-(W+150-STEP*(i-t0))))/124,0,1)*min(1,w/124)*.97
        f=f*(1-a[None,:,None])+np.array((22,18,15),np.float32)*a[None,:,None]
    at=[(y-H/2)/1.06+H/2+shake[i,1],x/1.06+4+shake[i,0]]
    res.append(np.stack([map_coordinates(f[...,k],at,order=1,mode='nearest') for k in range(3)],-1))
sp.run(['ffmpeg','-v','error','-y','-f','rawvideo','-pix_fmt','rgb24','-s',f'{W}x{H}','-r','24','-i','-','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p','-colorspace','bt709','-c:v','libx264','-crf','12',out],input=np.clip(res,0,255).astype(np.uint8).tobytes(),check=True)
