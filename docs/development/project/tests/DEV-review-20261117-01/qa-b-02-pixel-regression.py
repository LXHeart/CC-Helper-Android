from pathlib import Path
from PIL import Image, ImageChops
import argparse,json
p=Path(__file__).resolve().parent
arg=argparse.ArgumentParser();arg.add_argument('--prefix',required=True);arg.add_argument('--output',required=True);a=arg.parse_args()
source=Image.open(p/'qa-b2-input-G.png').convert('RGBA');assembled=Image.new('RGBA',source.size);checks=[]
xs=[0,101,201,301];ys=[0,61,121,181]
for i in range(9):
    im=Image.open(p/(a.prefix+str(i+1)+'.png')).convert('RGBA');box=(xs[i%3],ys[i//3],xs[i%3+1],ys[i//3+1]);expected=source.crop(box)
    extrema=ImageChops.difference(im,expected).getextrema() if im.size==expected.size else None
    equal=extrema is not None and all(lo==hi==0 for lo,hi in extrema)
    checks.append({'cell':i+1,'source_box':box,'actual_size':im.size,'rgba_diff_extrema':extrema,'equal':equal});assembled.paste(im,box[:2])
all_extrema=ImageChops.difference(assembled,source).getextrema();passed=all(c['equal'] for c in checks) and all(lo==hi==0 for lo,hi in all_extrema)
r={'prefix':a.prefix,'cells':checks,'reassembled_diff_extrema':all_extrema,'pass':passed};(p/a.output).write_text(json.dumps(r,indent=2)+'\n');print(json.dumps({'pass':passed,'equal_cells':sum(c['equal'] for c in checks),'count':9}));raise SystemExit(0 if passed else 1)
