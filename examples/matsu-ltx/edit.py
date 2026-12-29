"""カットをつなぐ。カット表 CUTS がすべての基準。名前と長さは ../matsu と同じなので、音の mix.py がそのまま使える。
usage: edit.py TAKES_DIR WORK_DIR
(名前, 素材-シード, 開始秒, 出力フレーム数, 速度, 追加フィルタ)"""
import json, pathlib, subprocess, sys
T, W = (pathlib.Path(p).resolve() for p in sys.argv[1:3])
C = W / 'cut'; C.mkdir(parents=True, exist_ok=True)
CUTS = json.load(open(pathlib.Path(__file__).with_name('cuts.json')))
SHAKE = ("crop=w=iw*0.93:h=ih*0.93:x='(iw-ow)/2*(1+0.55*sin(n*2.3)+0.4*sin(n*3.7))'"
         ":y='(ih-oh)/2*(1+0.6*sin(n*2.9+1)+0.35*sin(n*4.3))',scale=960:540")
# 撮影素材 (MJPEG) は 0-255 の bt601、黒コマや合成は 16-235。混ぜると黒が灰色に浮くので、全部 16-235 の bt709 にそろえる
CONV = 'scale=in_range={}:in_color_matrix=bt601:out_range=tv:out_color_matrix=bt709,format=yuv420p,setparams=range=tv:colorspace=bt709:color_primaries=bt709:color_trc=bt709'
TAG = ['-color_range', 'tv', '-colorspace', 'bt709', '-color_primaries', 'bt709', '-color_trc', 'bt709']
ps, t, TL = [], 0, {}
for i, (n, src, s, fr, sp, vf) in enumerate(CUTS):
    o = C / f'{i+1:02d}.mov'; TL[n] = round(t / 24, 4); t += fr
    f = [vf.replace('SHAKE', SHAKE)] if vf else []
    if src:
        path = W / 'wait-comp.mp4' if src == 'wait-comp' else T / f'{src}.avi'
        inp = ['-ss', str(s), '-i', str(path)]
        f.insert(0, CONV.format('tv' if src == 'wait-comp' else 'pc'))
        if src != 'wait-comp': f.insert(0, 'crop=960:540')       # 960x544 から 16:9 に
        if sp != 1: f.insert(0, f'setpts=PTS/{sp}')
    else:
        inp = ['-f', 'lavfi', '-i', 'color=black:s=960x540:r=24']
    ps.append((o, fr, subprocess.Popen(['ffmpeg', '-nostdin', '-v', 'error', '-y', *inp, '-vf', ','.join(f) or 'null', '-frames:v', str(fr),
               '-an', '-r', '24', '-c:v', 'libx264', '-crf', '12', '-preset', 'fast', '-pix_fmt', 'yuv420p', *TAG, str(o)])))
TL['end'] = t / 24
for o, fr, p in ps:
    assert p.wait() == 0, o
    n = int(subprocess.run(['ffprobe', '-v', 'error', '-count_packets', '-show_entries', 'stream=nb_read_packets', '-of', 'csv=p=0', str(o)],
                           capture_output=True, text=True).stdout.strip().strip(','))
    assert n == fr, (o, n, fr)
(C / 'list.txt').write_text(''.join(f"file '{o}'\n" for o, _, _ in ps))
json.dump(TL, open(W / 'timeline.json', 'w'), indent=1); print(TL)
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'concat', '-safe', '0', '-i', str(C / 'list.txt'),
                '-c:v', 'libx264', '-crf', '15', '-preset', 'slow', '-pix_fmt', 'yuv420p', *TAG, str(C / 'v.mp4')], check=True)
