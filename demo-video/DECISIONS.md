# demo-video — decisions

## Outputs
| File | Length | Size | Notes |
|---|---|---|---|
| `out/ai-front-desk-demo.mp4` | 1:28 | 5.6 MB | 1920×1080, 30 fps, H.264, no audio, faststart. Closing + footer signature "// Eng.Tala Al Safadi" |
| `out/ai-front-desk-demo-whitelabel.mp4` | 1:28 | 5.6 MB | identical edit, no name or signature anywhere |
| `out/ai-front-desk-demo-mostaql.mp4` | 1:23 | 5.2 MB | portfolio (Mostaql): branded edit without the call-to-action closing slide, counter 10/10 |
| `out/ai-front-desk-short.mp4` | 0:32 | 3.0 MB | 1080×1350 (4:5), white-label: hook → booking → voice/handoff → image → dashboard → closing |
| `out/ai-front-desk-proposal.pdf` | 5 pages | 0.4 MB | white-label sales deck |
| `out/khamsat-reply.md` | — | — | Arabic reply, no links or contact details |

## Source footage (Google Drive, downloaded through the Drive connector, ≤10 MB per file)
chat01 inquiry · chat02 unknown question → offer staff · chat03 handoff notice + staff reply + resolve · chat04 injection image (0–3.6 s) and voice note → handoff (3.6 s→) · chat05 full booking FD-MPKD · chat06 photo of a document → price · dash01 live pipeline · dash02 booking FD-3SEB lights up + bookings page · dash03 bookings, handoffs, pipeline.

## Scenes (full version, 11)
hook · problem · inquiry · unknown question · booking (chat + dashboard) · voice → handoff → staff reply · image · prompt injection refused · team dashboard (bookings, handoffs, pipeline) · how we customize it (Paper) · closing. The dashboard clip without a booking (dash01) was removed on request to avoid repeating «لحظياً».
**Dropped:** "slot taken" and "any business / switch dataset" (no footage; never invented).
Length is 1:41, under the 2:00 target, because there's ~95 s of usable footage; padding with slow cards would weaken it.

## Privacy
- Browser bar (tabs, URLs, extensions) cropped out of every clip.
- Owner's full name and phone number blurred automatically in the chat clips (`build/redact.py`: OpenCV template matching on binarised text, multi-scale + extra samples for the zoomed part and the inline sentence), and with fixed boxes on the dashboard bookings/handoffs pages (`build/build.py`).
- The face in the document photo is blurred.
- Still visible on purpose: the customer's first name «تالا» in the dashboard feed (a demo customer name), and the dashboard link `system-kappa-two.vercel.app/handoffs` inside the staff notice (login-protected, no personal data). Blur them too if you prefer.
- "Demo · sample data" tag on every recording scene. No unmeasured claims.

## Rebuild
`python3 build/redact.py raw` (needs `opencv-python-headless`), then `python3 build/build.py all` (ffmpeg + Playwright). Raw clips are gitignored (they contain personal data).
