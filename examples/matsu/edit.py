"""カットをつなぐ。カット表 CUTS がすべての基準で、秒数を変えたらこれと mix.py を動かし直す。
usage: edit.py TAKES_DIR WORK_DIR
(名前, 素材, 開始秒, 出力フレーム数, 速度, 追加フィルタ)"""
import subprocess, json, pathlib, sys
T,W=map(lambda p:pathlib.Path(p).resolve(),sys.argv[1:3]); C=W/'cut'; C.mkdir(parents=True,exist_ok=True)
SH="crop=w=iw*0.93:h=ih*0.93:x='(iw-ow)/2*(1+0.55*sin(n*2.3)+0.4*sin(n*3.7))':y='(ih-oh)/2*(1+0.6*sin(n*2.9+1)+0.35*sin(n*4.3))',scale=864:480"
CUTS=[('a','veranda',0,209,1,"curves=all='0/0.015 0.1/0.125 0.5/0.52 1/0.98'"),
('b','chime',0,106,1,'eq=saturation=.8'),
('gate','gate',.9,43,1,''),
('side','run-comp',0,30,1,''),
('paw1','paws-a',.5,17,1,SH+',eq=gamma=1.2'),
('bird','roofs',.4,86,.75,'minterpolate=fps=24:mi_mode=mci:mc_mode=aobmc:me_mode=bidir:vsbmc=1'),
('paw2','paws-b',.8,12,1,SH+',eq=gamma=1.2'),
('leap','leap',.95,32,1,''),
('stairs','stairs',.4,56,1,'eq=gamma=1.15'),
('d','listen',0,89,1,''),
('e','wait-comp',0,336,1,''),
('f','ears',0,140,1,'eq=gamma=.78:saturation=.8,colorbalance=bh=-.08:rs=.02'),
('blk',None,0,17,1,''),
('g','home',2.8,144,.667,'minterpolate=fps=24:mi_mode=blend,tpad=stop_mode=clone:stop_duration=3,eq=gamma=1.5,fade=t=in:d=0.5,fade=t=out:st=5.0:d=1')]
ps=[];t=0;TL={}
for i,(n,src,s,fr,sp,vf) in enumerate(CUTS):
    o=C/f'{i+1:02d}.mov'; TL[n]=round(t/24,4); t+=fr
    inp=['-ss',str(s),'-i',str((W if src.endswith('-comp') else T)/f'{src}.mp4')] if src else ['-f','lavfi','-i','color=black:s=864x480:r=24']
    f=','.join(x for x in ([f'setpts=PTS/{sp}'] if sp!=1 else [])+[vf] if x) or 'null'
    ps.append((o,fr,subprocess.Popen(['ffmpeg','-nostdin','-v','error','-y',*inp,'-vf',f,'-frames:v',str(fr),'-an','-r','24','-c:v','libx264','-crf','14','-preset','fast','-pix_fmt','yuv420p',str(o)])))
TL['end']=t/24
for o,fr,p in ps:
    assert p.wait()==0,o
    n=int(subprocess.run(['ffprobe','-v','error','-count_packets','-show_entries','stream=nb_read_packets','-of','csv=p=0',str(o)],capture_output=True,text=True).stdout.strip().strip(','))
    assert n==fr,(o,n,fr)
(C/'list.txt').write_text(''.join(f"file '{o}'\n" for o,_,_ in ps)); json.dump(TL,open(W/'timeline.json','w'),indent=1); print(TL)
subprocess.run(['ffmpeg','-v','error','-y','-f','concat','-safe','0','-i',str(C/'list.txt'),'-c:v','libx264','-crf','16','-preset','slow','-pix_fmt','yuv420p',str(C/'v.mp4')],check=True)
