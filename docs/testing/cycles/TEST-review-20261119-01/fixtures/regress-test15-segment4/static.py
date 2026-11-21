from pathlib import Path
import json,re,hashlib,datetime
root=Path.cwd();base=root/'docs/testing/cycles/TEST-review-20261119-01/fixtures/regress-test15-segment4';cycle=base.parent.parent
patch=root/'docs/development/project/tests/DEV-review-20261117-01/test15-20261120/mini-images-diff.patch'
oldbase={x['path']:x['sha256'] for x in json.loads((cycle/'inputs/source-baseline.json').read_text())['files']}
sections=re.split(r'(?m)^--- before/',patch.read_text())[1:];reversed=[];oldtexts={}
for sec in sections:
 name=sec.splitlines()[0];current=(root/name).read_text();old=current
 hunks=re.split(r'(?m)^@@[^\n]*\n',sec)[1:]
 for h in reversed(hunks) if False else hunks[::-1]:
  lines=h.splitlines(keepends=True);before=''.join(x[1:] for x in lines if x[:1] in [' ','-']);after=''.join(x[1:] for x in lines if x[:1] in [' ','+']);count=old.count(after)
  if count!=1:raise ValueError((name,count))
  old=old.replace(after,before,1)
 digest=hashlib.sha256(old.encode()).hexdigest();oldtexts[name]=old
 reversed.append({'path':name,'currentSha256':hashlib.sha256(current.encode()).hexdigest(),'reconstructedBeforeSha256':digest,'original198Sha256':oldbase.get(name),'matchesOriginal198':digest==oldbase.get(name)})
# static closure traversed local require edges. No execution of business modules.
queue=['miniprogram/pages/kit/img.js','miniprogram/pages/kit/collage.js'];seen={}
while queue:
 name=queue.pop(0)
 if name in seen:continue
 text=(root/name).read_text();code=re.sub(r'/\*[\s\S]*?\*/|//[^\n]*','',text);deps=[]
 for dep in re.findall(r'require\([\"\']([^\"\']+)[\"\']\)',code):
  if dep.startswith('.'):
   p=(root/name).parent/dep
   if not p.suffix:p=p.with_suffix('.js')
   rel=str(p.resolve().relative_to(root));deps.append(rel);queue.append(rel)
 hits=[{'line':k+1,'code':line.strip()} for k,line in enumerate(code.splitlines()) if re.search(r'\bwx\s*\.\s*(request|uploadFile|connectSocket)\s*\(|require\([^)]*[/\"\']ai[.\"\']|\bai\s*\.',line)]
 seen[name]={'sha256':hashlib.sha256(text.encode()).hexdigest(),'dependencies':deps,'externalHits':hits}
img=(root/'miniprogram/pages/kit/img.js').read_text();collage=(root/'miniprogram/pages/kit/collage.js').read_text()
oldimg=oldtexts['miniprogram/pages/kit/img.js'];oldcollage=oldtexts['miniprogram/pages/kit/collage.js']
compress=img[img.index('  /* ---------------- 压缩'):img.index('  /* ---------------- 尺寸')];oldcompress=oldimg[oldimg.index('  /* ---------------- 压缩'):oldimg.index('  /* ---------------- 尺寸')]
geometry=collage[collage.index('  plan(){'):collage.index('  onExport(){')];oldgeometry=oldcollage[oldcollage.index('  plan(){'):oldcollage.index('  onExport(){')]
kit=root/'miniprogram/utils/kit.js'
data={'time':datetime.datetime.now(datetime.timezone.utc).isoformat(),'method':'read-only source inspection and reverse documented image diff in memory, verified against original198 SHA where applicable; no test/build gate', 'closure':seen,'closureFiles':len(seen),'zeroNetworkAndAI':all(not x['externalHits'] for x in seen.values()),'reverseDiff':reversed,'unchanged':{'compressionIteration':compress==oldcompress,'collagePlanAndDrawing':geometry==oldgeometry,'kitPureGeometry':hashlib.sha256(kit.read_bytes()).hexdigest()==oldbase['miniprogram/utils/kit.js']},'sharedExitCallsites':[{'file':'miniprogram/pages/kit/img.js','line':283,'use':'compress exportWorkCanvas(canvas,jpg,quality); no gridIndex'},{'file':'miniprogram/pages/kit/img.js','line':411,'use':'resize/watermark exportWorkCanvas(canvas,format,0.92); no gridIndex'},{'file':'miniprogram/pages/kit/img.js','line':420,'use':'compress/resize/watermark kitimg.saveToAlbum(actual path)'},{'file':'miniprogram/pages/kit/collage.js','line':217,'use':'saveBatchCanvas optional gridIndex to exportWorkCanvas'},{'file':'miniprogram/pages/kit/collage.js','line':219,'use':'grid/stitch common kitimg.saveToAlbum(actual path)'},{'file':'miniprogram/pages/kit/collage.js','line':232,'use':'grid explicitly c.index'},{'file':'miniprogram/pages/kit/collage.js','line':273,'use':'stitch omits gridIndex; reserve suffix empty'},{'file':'miniprogram/utils/kit-img.js','line':125,'use':'single wx.saveImageToPhotosAlbum filePath=tempPath; live endpoint captures correlate'}],'defaultNaming':'reserve suffix empty unless integer gridIndex1..16; ordinary outputs proven by037I03 and039I03','runtimeEvidence':'R15-037-I02-before-cold.json probe network request/upload/connectSocket all zero, 48 intercepted saves; actual files are captures'}
(base/'R15-038-I01-static.json').write_text(json.dumps(data,ensure_ascii=False,indent=2))
print(json.dumps({'closureFiles':len(seen),'zeroNetworkAndAI':data['zeroNetworkAndAI'],'unchanged':data['unchanged'],'beforeHashMatch':[(x['path'],x['matchesOriginal198']) for x in reversed]},ensure_ascii=False))
