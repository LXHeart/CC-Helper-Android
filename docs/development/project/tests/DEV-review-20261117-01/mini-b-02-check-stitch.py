from pathlib import Path
from PIL import Image
import json, hashlib

p = Path(__file__).resolve().parent
im = Image.open(p / 'mini-b-02-stitch.png').convert('RGB')
colors = {'red': (255, 0, 0), 'green': (0, 255, 0), 'blue': (0, 0, 255), 'yellow': (255, 255, 0)}
points = {
    'C': {'red': (10, 10), 'green': (630, 10), 'blue': (10, 501), 'yellow': (630, 501)},
    'A': {'red': (10, 548), 'green': (630, 548), 'blue': (10, 911), 'yellow': (630, 911)},
}
checks = {label: {c: {'point': xy, 'actual': im.getpixel(xy), 'expected': colors[c],
                     'pass': im.getpixel(xy) == colors[c]} for c, xy in ps.items()}
          for label, ps in points.items()}
# Compare known source lettering independently of the app's drawing calls.
labels = {}
for label, box, wh in [('C', (0, 0, 640, 512), (640, 512)), ('A', (0, 538, 640, 922), (640, 384))]:
    src = Image.open(p / f'qa-b2-input-{label}.png').convert('RGB').resize(wh, Image.Resampling.BILINEAR)
    actual = im.crop(box)
    am = [max(v) < 80 for v in actual.getdata()]
    bm = [max(v) < 80 for v in src.getdata()]
    inter = sum(x and y for x, y in zip(am, bm))
    union = sum(x or y for x, y in zip(am, bm))
    ratio = inter / union
    labels[label] = {'region': box, 'blackMaskIoU': ratio, 'actualBlackPixelCount': sum(am),
                     'expectedBlackPixelCount': sum(bm), 'threshold': 0.98, 'pass': ratio >= 0.98}
white = all(v == (255, 255, 255) for v in im.crop((0, 513, 640, 537)).getdata())
result = {
    'output': 'mini-b-02-stitch.png',
    'sha256': hashlib.sha256((p / 'mini-b-02-stitch.png').read_bytes()).hexdigest(),
    'bytes': (p / 'mini-b-02-stitch.png').stat().st_size,
    'expectedOutput': [640, 922], 'actualOutput': im.size, 'order': ['C', 'A'],
    'sourceSizes': {'C': [300, 240], 'A': [300, 180]},
    'plannedWidth': 1000, 'plannedHeight': 1440, 'plannedGap': 40, 'scale': 0.64,
    'cornerChecks': checks, 'letterContentChecks': labels,
    'whiteGapInterior': {'box': [0, 513, 640, 537], 'pass': white},
    'visualRead': True,
    'visualObservation': 'C above A; full labels, eight corner blocks and white gap visible; no magnified or cropped content',
    'checksPass': im.size == (640, 922) and white and
                  all(c['pass'] for s in checks.values() for c in s.values()) and
                  all(c['pass'] for c in labels.values()),
    'scope': 'author native artifact only; interpolation tolerance for letter masks; album boundary mocked',
}
(p / 'mini-b-02-stitch-checks.json').write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n')
print(json.dumps(result, ensure_ascii=False, indent=2))
