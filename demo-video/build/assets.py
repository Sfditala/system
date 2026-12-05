# Generates HTML for title cards / caption overlays, renders them with Playwright (render.js).
import json, sys, os
W, H, VARIANT = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]   # VARIANT: brand | white
OUT = sys.argv[4]; os.makedirs(OUT, exist_ok=True)
SIGN = '// Eng.Tala Al Safadi' if VARIANT == 'brand' else ''
TOTAL = int(sys.argv[5]) if len(sys.argv) > 5 else 9
S = W / 1920 if W >= H else W / 1080           # scale factor
FONTS = '<link href="https://fonts.googleapis.com/css2?family=IBM+Plex+Sans+Arabic:wght@400;600;700&family=Manrope:wght@800&family=Playfair+Display:ital,wght@1,600&family=VT323&display=swap" rel="stylesheet">'
BASE = f'''<style>*{{margin:0;padding:0;box-sizing:border-box}}html,body{{width:{W}px;height:{H}px;overflow:hidden}}
body{{font-family:'IBM Plex Sans Arabic',sans-serif;direction:rtl;position:relative}}
.vt{{font-family:'VT323',monospace;direction:ltr}}
.night{{background:#0B0A0D;color:#F7F3F1}}
.night::before{{content:"";position:absolute;inset:0;background:radial-gradient({900*S}px {600*S}px at 100% 0,rgba(224,49,79,.24),transparent 60%),radial-gradient(rgba(247,243,241,.07) 1px,transparent 1.4px) 0 0/{28*S}px {28*S}px}}
.stage{{background:linear-gradient(115deg,#3F0711,#7E0C20);color:#fff}}
.stage::before{{content:"";position:absolute;inset:0;background:repeating-linear-gradient(115deg,rgba(255,255,255,.035) 0 2px,transparent 2px {26*S}px)}}
.paper{{background:#F7F3F1;color:#121014}}
.wrap{{position:absolute;inset:0;padding:{110*S}px {130*S}px;display:flex;flex-direction:column;justify-content:center;z-index:1}}
.tag{{font-size:{44*S}px;color:#FF6D86;letter-spacing:2px;text-align:right}}
.stage .tag{{color:#FBE7EA}}
h1{{font-weight:700;font-size:{88*S}px;line-height:1.3;margin-top:{24*S}px}}
.foot{{position:absolute;left:{130*S}px;right:{130*S}px;bottom:{50*S}px;display:flex;align-items:center;gap:{22*S}px;z-index:3;direction:ltr}}
.bar{{flex:1;height:{3*S}px;background:rgba(255,255,255,.18);position:relative}}
.paper .bar{{background:rgba(18,16,20,.18)}}
.bar span{{position:absolute;left:0;top:0;height:100%;background:#E0314F}}
.bar span::after{{content:"";position:absolute;right:-{7*S}px;top:-{6*S}px;width:{15*S}px;height:{15*S}px;border-radius:50%;background:#E0314F;box-shadow:0 0 {14*S}px #E0314F}}
.cnt{{font-size:{36*S}px;opacity:.85}} .sig{{font-size:{30*S}px;opacity:.7}}
</style>'''
def foot(n):
    pct = 100 * n / TOTAL
    sig = f'<span class="vt sig">{SIGN}</span>' if SIGN else '<span class="vt sig">Demo · sample data</span>'
    return f'<div class="foot"><span class="vt cnt">{n:02d}/{TOTAL:02d}</span><div class="bar"><span style="width:{pct:.0f}%"></span></div>{sig}</div>'
def page(cls, inner, n): return f'<!doctype html><html><head><meta charset="utf-8">{FONTS}{BASE}</head><body class="{cls}"><div class="wrap">{inner}</div>{foot(n)}</body></html>'
items = []
def add(name, html, transparent=False): items.append({'name': name, 'html': html, 'transparent': transparent})

# cards
add('hook', page('stage', f'<div class="vt tag">&gt; AI FRONT DESK</div><h1>عملاؤك بيسألوا… وبيحجزوا…<br>حتى لما فريقك مش موجود</h1>', 1))
rows = ''.join(f'<div style="display:flex;gap:{24*S}px;align-items:center;font-size:{46*S}px;font-weight:600;background:#17141B;border:1px solid #2A232B;border-radius:{20*S}px;padding:{26*S}px {36*S}px;margin-top:{20*S}px"><span class="vt" style="color:#E0314F;font-size:{54*S}px">0{i+1}</span>{t}</div>'
               for i, t in enumerate(['رسائل متكررة بتاخد وقت الفريق', 'مواعيد بتضيع لأن الرد تأخر', 'حالات مهمة ما بتوصل للشخص الصح']))
add('problem', page('night', f'<div class="vt tag">&gt; THE PROBLEM</div>{rows}', 2))
steps = ''.join(f'<div style="background:#FFFDFB;border:{3*S}px solid #121014;box-shadow:{10*S}px {10*S}px 0 #121014;border-radius:{16*S}px;padding:{28*S}px {30*S}px"><div class="vt" style="font-size:{76*S}px;color:#B3122E;text-align:right;line-height:1">{n}</div><div style="font-size:{34*S}px;font-weight:700;margin-top:{10*S}px;line-height:1.45">{t}</div></div>'
                for n, t in [('01', 'نفهم نشاط العميل'), ('02', 'نضيف معلوماته وخدماته ومواعيده'), ('03', 'نربطه بقنواته وأنظمته'), ('04', 'نختبر ونسلّم مع دعم')])
cols = 4 if W >= H else 2
add('custom', page('paper', f'<div class="vt tag" style="color:#B3122E">&gt; HOW WE CUSTOMIZE IT</div><h1 style="font-size:{70*S}px">نفس النظام… لأي نشاط</h1><div style="display:grid;grid-template-columns:repeat({cols},1fr);gap:{26*S}px;margin-top:{36*S}px">{steps}</div><div style="margin-top:{36*S}px;font-size:{32*S}px;color:#3a3236">مكاتب خدمات · عيادات · صالونات · مراكز تدريب</div>', TOTAL if os.environ.get('FD_NO_CLOSING') else TOTAL - 1))
sigline = f'<div class="vt" style="font-size:{40*S}px;margin-top:{30*S}px;opacity:.9">{SIGN}</div>' if SIGN else ''
add('closing', page('stage', f'<div class="vt tag">&gt; AI FRONT DESK</div><h1>نبنيه لعملائك…{'<br>' if W < H else ' '}تحت اسمك</h1><div style="font-size:{40*S}px;font-weight:600;margin-top:{22*S}px;color:#FBE7EA;line-height:1.6">نخصّصه لكل عميل ونطوّره معك{'<br>' if W < H else ' · '}ابدأ بتجربة مع أول عميل</div><div class="vt" style="font-size:{34*S}px;margin-top:{20*S}px;opacity:.75">Demo · sample data</div>{sigline}', TOTAL))

# caption overlays (transparent): bottom-third Ink bar + small demo tag + footer
def cap(name, text, n):
    html = f'''<!doctype html><html><head><meta charset="utf-8">{FONTS}{BASE}</head><body style="background:transparent;color:#F7F3F1">
    <div style="position:absolute;left:50%;transform:translateX(-50%);bottom:{120*S}px;max-width:{1500*S}px;background:rgba(18,16,20,.85);border:1px solid #2A232B;border-radius:{20*S}px;padding:{22*S}px {44*S}px;color:#F7F3F1;font-size:{46*S}px;font-weight:700;text-align:center;line-height:1.4;box-shadow:0 {10*S}px {40*S}px rgba(0,0,0,.45)">{text}</div>
    <div class="vt" style="position:absolute;top:{36*S}px;left:{40*S}px;font-size:{30*S}px;color:#FF6D86;background:rgba(11,10,13,.75);padding:{4*S}px {14*S}px;border-radius:{8*S}px">Demo · sample data</div>
    {foot(n)}</body></html>'''
    add(name, html, True)
for c in json.load(open(sys.argv[6])) if len(sys.argv) > 6 else []:
    cap(c['name'], c['text'], c['n'])
json.dump({'W': W, 'H': H, 'items': items}, open(os.path.join(OUT, 'items.json'), 'w'), ensure_ascii=False)
