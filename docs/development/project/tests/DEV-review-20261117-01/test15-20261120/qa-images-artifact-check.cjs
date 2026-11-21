const h=require('./qa-images-media.cjs');
(async()=>{
 const get=n=>JSON.parse(h.fs.readFileSync(h.path.join(h.dir,'qa-images-'+n+'.json'))),load=n=>h.Jimp.read(h.path.join(h.dir,n));
 const first=get('watermark-tile-captures'),failed=get('watermark-failed-captures'),retry=get('watermark-retry-captures'),single=get('watermark-single-captures'),alpha=get('watermark-alpha-captures'),trace=get('watermark-tile-trace');
 for(const xs of [first,failed,retry,single,alpha])h.assert.equal(xs.length,1);
 h.assert.equal(first[0].fail,false);h.assert.equal(failed[0].fail,true);h.assert.equal(retry[0].fail,false);h.assert.notEqual(first[0].sha256,retry[0].sha256);h.assert.notEqual(retry[0].sha256,single[0].sha256);h.assert.deepEqual([first[0].w,first[0].h],[800,600]);
 const out=await load(alpha[0].local),source=await h.Jimp.read(h.path.join(h.root,'docs/testing/cycles/TEST-review-20261119-01/fixtures/round-1-d/TR19D-alpha.png'));
 // Background pixels near opaque source edges are excluded; translucent text is expected
 // on some transparent pixels, so a single nearly-white pixel cannot prove white fill.
 const values=[];for(let y=5;y<195;y++)for(let x=5;x<295;x++){
  if([[0,0],[-4,0],[4,0],[0,-4],[0,4]].some(([dx,dy])=>h.Jimp.intToRGBA(source.getPixelColor(x+dx,y+dy)).a!==0))continue;
  const c=h.Jimp.intToRGBA(out.getPixelColor(x,y));h.assert.equal(c.a,255);values.push(Math.min(c.r,c.g,c.b));
 }
 values.sort((a,b)=>a-b);const white={pixels:values.length,min:values[0],median:values[Math.floor(values.length/2)],fractionNearWhite:values.filter(x=>x>240).length/values.length};h.assert.ok(white.pixels>30000);h.assert.ok(white.min>150,'no black background in source transparent interior');h.assert.ok(white.median>250);h.assert.ok(white.fractionNearWhite>.95);
 h.save('watermark-result',{result:'PASS',method:'native successful branches before alpha sampling assertion, plus offline same original artifact analysis; no replay',first:first[0],failed:failed[0],retry:retry[0],single:single[0],alpha:alpha[0],white,traceRows:trace.rows,angleDegrees:-30,originalSinglePixel:{at:[20,20],value:240,reason:'watermark stroke at this location; not a white-fill failure'}});
 console.log(JSON.stringify({result:'PASS',white,rows:trace.rows}));
})().catch(e=>{console.error(e);process.exitCode=1});
