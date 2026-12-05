import json, os, subprocess, sys
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, 'raw'); B = os.path.join(ROOT, 'build'); OUT = os.path.join(ROOT, 'out'); os.makedirs(OUT, exist_ok=True)
NODE = f"NODE_PATH={subprocess.check_output(['npm','root','-g']).decode().strip()}"
def sh(c): subprocess.run(c, shell=True, check=True)

# clip sources: crop removes the browser bar (tabs + URL); blur hides real name/phone; speed shortens waiting
CLIPS = {
 'chat01': dict(crop='720:791:0:105', speed=1.25),
 'chat02': dict(crop='720:791:0:105', speed=1.25),
 'chat03': dict(crop='720:791:0:105', speed=1.3),
 'chat04': dict(crop='720:791:0:105', speed=1.2),
 'chat05': dict(crop='720:791:0:105', speed=1.3),
 'chat06': dict(crop='720:791:0:105', speed=1.2),
 'dash01': dict(crop='1252:950:0:130', speed=1.6),
 'dash02': dict(crop='1252:950:0:130', speed=1.15),
 'dash03': dict(crop='848:644:0:88', speed=1.0, blur=[(230,237,260,120,0,5.4),(650,204,165,30,5.4,8.0),(520,252,285,80,5.4,8.0)]),
}

def make(variant, W, H, scenes, total, outname):
    tag = f'{variant}-{W}x{H}'; A = os.path.join(B, 'assets-' + tag); os.makedirs(A, exist_ok=True)
    caps = [dict(name=f"cap{i}", text=c['text'], n=c['n']) for i, s in enumerate(scenes) for c in s.get('caps', [])]
    for i, s in enumerate(scenes):   # unique overlay names per scene/caption
        for j, c in enumerate(s.get('caps', [])): c['png'] = f"cap_{i}_{j}"
    capspec = [dict(name=c['png'], text=c['text'], n=c['n']) for s in scenes for c in s.get('caps', [])]
    json.dump(capspec, open(os.path.join(A, 'caps.json'), 'w'), ensure_ascii=False)
    sh(f"python3 {B}/assets.py {W} {H} {variant} {A} {total} {A}/caps.json")
    # background for recording scenes (night, no footer)
    sh(f"python3 - <<'EOF'\nimport json\nd=json.load(open('{A}/items.json'))\nh=d['items'][1]['html']\nimport re\nh=re.sub(r'<div class=\"wrap\">.*?</div><div class=\"foot\">.*?</div></body>', '</body>', h, flags=re.S)\nd['items'].append(dict(name='bg', html=h, transparent=False))\njson.dump(d, open('{A}/items.json','w'), ensure_ascii=False)\nEOF")
    sh(f"{NODE} node {B}/render.js {A}")
    segs = []
    land = W >= H
    maxw, maxh, top = (1560, 820, 70) if land else (1000, 1000, 120)
    for i, s in enumerate(scenes):
        seg = os.path.join(A, f"seg{i:02d}.mp4"); segs.append(seg)
        if s['type'] == 'card':
            d = s['dur']
            sh(f"ffmpeg -v error -y -loop 1 -t {d} -i {A}/{s['card']}.png -vf \"fps=30,format=yuv420p,fade=t=in:st=0:d=0.3,fade=t=out:st={d-0.3}:d=0.3\" -c:v libx264 -crf 20 -preset medium -an {seg}")
            continue
        c = CLIPS[s['clip']]; sp = c['speed']
        ss, to = s.get('ss', 0), s.get('to')
        cw, ch = [int(v) for v in c['crop'].split(':')[:2]]
        sc = min(maxw / cw, maxh / ch); vw, vh = int(cw * sc) // 2 * 2, int(ch * sc) // 2 * 2
        x, y = (W - vw) // 2, top + (maxh - vh) // 2
        f = f"[0:v]crop={c['crop']}"
        chain = f + "[c0]"; last = 'c0'
        for k, (bx, by, bw, bh, t0, t1) in enumerate(c.get('blur', [])):
            chain += f";[{last}]split[m{k}][n{k}];[n{k}]crop={bw}:{bh}:{bx}:{by},boxblur=luma_radius={min(14,bh//2-1)}:luma_power=2:chroma_radius={min(7,bh//4-1)}:chroma_power=2[b{k}];[m{k}][b{k}]overlay={bx}:{by}:enable='between(t,{t0},{t1})'[c{k+1}]"; last = f"c{k+1}"
        chain += f";[{last}]setpts=PTS/{sp},fps=30,scale={vw}:{vh}:flags=lanczos[v];[1:v][v]overlay={x}:{y}[o0]"
        src = f"{RAW}/clean/{s['clip']}.mp4" if os.path.exists(f"{RAW}/clean/{s['clip']}.mp4") else f"{RAW}/{s['clip']}.mp4"
        inputs = f"-i {src} -loop 1 -i {A}/bg.png"; last = 'o0'
        for j, cp in enumerate(s.get('caps', [])):
            inputs += f" -loop 1 -i {A}/{cp['png']}.png"
            st, en = cp.get('from', 0), cp.get('until', 999)
            chain += f";[{last}][{j+2}:v]overlay=0:0:enable='between(t,{st},{en})'[o{j+1}]"; last = f"o{j+1}"
        dur = ((to if to else float(subprocess.check_output(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',src]).decode())) - ss) / sp
        chain += f";[{last}]format=yuv420p,fade=t=in:st=0:d=0.25,fade=t=out:st={dur-0.25:.2f}:d=0.25[out]"
        trim = f"-ss {ss}" + (f" -to {to}" if to else "")
        sh(f"ffmpeg -v error -y {trim} {inputs.replace('-i '+RAW, '-i '+RAW, 1)} -filter_complex \"{chain}\" -map [out] -t {dur:.2f} -r 30 -c:v libx264 -crf 20 -preset medium -an {seg}")
    lst = os.path.join(A, 'list.txt'); open(lst, 'w').write(''.join(f"file '{p}'\n" for p in segs))
    sh(f"ffmpeg -v error -y -f concat -safe 0 -i {lst} -c:v libx264 -crf 20 -preset medium -pix_fmt yuv420p -r 30 -movflags +faststart -an {OUT}/{outname}")
    d = subprocess.check_output(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',f"{OUT}/{outname}"]).decode().strip()
    print(outname, d, os.path.getsize(f"{OUT}/{outname}") // 1024, 'KB')

def full(variant, closing=True):
    T = 11 if closing else 10
    sc = [
      dict(type='card', card='hook', dur=4.5),
      dict(type='card', card='problem', dur=5),
      dict(type='clip', clip='chat01', caps=[dict(text='يجاوب من معلومات النشاط فقط', n=3)]),
      dict(type='clip', clip='chat02', caps=[dict(text='ما بيخترع: إذا ما عرف، بيقول وبيعرض موظف', n=4)]),
      dict(type='clip', clip='chat05', caps=[dict(text='يعرض المواعيد المتاحة فعلاً', n=5, until=3.2),
                                             dict(text='يأكد قبل ما يحجز… ويعطي رمز الحجز', n=5, **{'from': 3.2})]),
      dict(type='clip', clip='dash02', to=6.6, caps=[dict(text='الحجز بيظهر فوراً عند الفريق', n=5)]),
      dict(type='clip', clip='chat04', ss=3.6, caps=[dict(text='يفهم الرسائل الصوتية', n=6, until=3.0),
                                                      dict(text='الحالات الحقيقية بتنتقل لموظف', n=6, **{'from': 3.0})]),
      dict(type='clip', clip='chat03', caps=[dict(text='والمساعد بيوقف لحد ما الموظف يحل الحالة', n=6)]),
      dict(type='clip', clip='chat06', ss=4.0, caps=[dict(text='يفهم الصور: وثيقة، صورة مرجعية، لقطة شاشة', n=7)]),
      dict(type='clip', clip='chat04', to=3.6, caps=[dict(text='وما بينخدع بتعليمات مخفية داخل الصور', n=8)]),
      dict(type='clip', clip='dash03', caps=[dict(text='الحجوزات عند الفريق مرتبة ومحدّثة', n=9, until=5.4),
                                             dict(text='والتحويلات بتنحل من نفس اللوحة', n=9, **{'from': 5.4, 'until': 8.0}),
                                             dict(text='كل خطوة بتظهر للفريق لحظياً', n=9, **{'from': 8.0})]),
      dict(type='card', card='custom', dur=6),
      dict(type='card', card='closing', dur=5),
    ]
    if not closing:   # portfolio version (Mostaql): no call-to-action slide
        os.environ['FD_NO_CLOSING'] = '1'
        make(variant, 1920, 1080, sc[:-1], T, 'ai-front-desk-demo-mostaql.mp4'); del os.environ['FD_NO_CLOSING']; return
    make(variant, 1920, 1080, sc, T, 'ai-front-desk-demo.mp4' if variant == 'brand' else 'ai-front-desk-demo-whitelabel.mp4')

def short():
    T = 6
    sc = [
      dict(type='card', card='hook', dur=3.5),
      dict(type='clip', clip='chat05', caps=[dict(text='يحجز من المواعيد المتاحة فعلاً', n=2)]),
      dict(type='clip', clip='chat04', ss=3.6, caps=[dict(text='يفهم الصوت… ويحوّل لموظف', n=3)]),
      dict(type='clip', clip='chat06', ss=4.0, caps=[dict(text='ويفهم الصور', n=4)]),
      dict(type='clip', clip='dash02', ss=2.0, to=6.6, caps=[dict(text='والفريق بيشوف كل شي لحظياً', n=5)]),
      dict(type='card', card='closing', dur=3.5),
    ]
    make('white', 1080, 1350, sc, T, 'ai-front-desk-short.mp4')

which = sys.argv[1] if len(sys.argv) > 1 else 'all'
if which in ('white', 'all'): full('white')
if which in ('brand', 'all'): full('brand')
if which in ('short', 'all'): short()
if which == 'mostaql': full('brand', closing=False)
