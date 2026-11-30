# Auto-blur the owner's phone number and full name in chat recordings (template matching on binarised text),
# plus a fixed blur over the face in the document photo (chat06).
import cv2, numpy as np, subprocess, sys, json
RAW = sys.argv[1]
ref = cv2.imread(f'{RAW}/../qa/c05.png')
def binz(img): g = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY); return (g > 185).astype(np.uint8) * 255
R = binz(ref)
T_PHONE = R[497:519, 20:114]; T_NAME = R[474:496, 20:142]
SCALES = [round(v, 2) for v in np.arange(0.85, 1.36, 0.05)]
TPL = [(cv2.resize(T, None, fx=sc, fy=sc), sc, kind) for sc in SCALES for T, kind in ((T_PHONE, 'phone'), (T_NAME, 'name'))]
ref2 = cv2.imread(f'{RAW}/../qa/c05_zoom.png'); R2 = binz(ref2)
T_PHONE2 = R2[630:656, 18:136]; T_NAME2 = R2[603:629, 18:104]
TPL += [(cv2.resize(T, None, fx=sc, fy=sc), sc * 1.17, kind) for sc in (0.95, 1.0, 1.05) for T, kind in ((T_PHONE2, 'phone'), (T_NAME2, 'name'))]
R3 = binz(cv2.imread(f'{RAW}/../qa/c03.png')); T_NAME3 = R3[456:478, 312:418]
TPL += [(cv2.resize(T_NAME3, None, fx=sc, fy=sc), sc, 'name') for sc in (0.95, 1.0, 1.05, 1.17, 1.22)]
def boxes(frame_bin):
    out = []
    for T, sc, kind in TPL:
        res = cv2.matchTemplate(frame_bin, T, cv2.TM_CCOEFF_NORMED)
        ys, xs = np.where(res >= 0.6)
        h, w = T.shape
        l, t, r, b = ((8, 30, 160, 6) if kind == 'phone' else (8, 6, 75, 6))   # phone: also cover the name beside/above it
        l, t, r, b = [int(v * sc) for v in (l, t, r, b)]
        for x, y in zip(xs, ys):
            out.append((max(0, x - l), max(0, y - t), x + w + r, y + h + b))
    return out
def process(name, face=None):
    src = f'{RAW}/{name}.mp4'
    info = json.loads(subprocess.check_output(['ffprobe', '-v', 'error', '-select_streams', 'v', '-show_entries', 'stream=width,height,r_frame_rate', '-of', 'json', src]))['streams'][0]
    W, H = info['width'], info['height']; fps = info['r_frame_rate']
    dec = subprocess.Popen(['ffmpeg', '-v', 'error', '-i', src, '-f', 'rawvideo', '-pix_fmt', 'bgr24', '-'], stdout=subprocess.PIPE)
    enc = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'bgr24', '-s', f'{W}x{H}', '-r', fps, '-i', '-', '-c:v', 'libx264', '-crf', '16', '-pix_fmt', 'yuv420p', f'{RAW}/clean/{name}.mp4'], stdin=subprocess.PIPE)
    n = 0; hits = 0; num, den = [int(v) for v in fps.split('/')]
    while True:
        buf = dec.stdout.read(W * H * 3)
        if len(buf) < W * H * 3: break
        f = np.frombuffer(buf, np.uint8).reshape(H, W, 3).copy()
        bx = boxes(binz(f)); hits += bool(bx)
        t = n * den / num
        if face and t >= face[0]: bx.append(face[1])
        for (x0, y0, x1, y1) in bx:
            x1, y1 = min(W, x1), min(H, y1)
            roi = f[y0:y1, x0:x1]
            if roi.size: f[y0:y1, x0:x1] = cv2.GaussianBlur(roi, (0, 0), 9)
        enc.stdin.write(f.tobytes()); n += 1
    enc.stdin.close(); enc.wait(); dec.wait()
    print(name, 'frames', n, 'frames with matches', hits)
for c in ['chat03', 'chat04']: process(c)

