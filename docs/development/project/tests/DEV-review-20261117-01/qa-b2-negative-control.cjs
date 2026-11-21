const fs=require('node:fs'),Module=require('node:module');
const original=Module._extensions['.js'];
const substitutions={
 gap:['gap:this.data.gapPx','gap:0'],
 scale:['p.w*scale,p.h*scale','p.w,p.h*scale'],
 continuation:['if(batch.permissionDenied) self.finishGrid(batch);','if(batch.results.some(r=>r.status==="failed")) self.finishGrid(batch);'],
 order:['this.setData({imgs:list});this.refreshStitch();','this.refreshStitch();']
};
Module._extensions['.js']=function(m,f){if(!f.endsWith('/pages/kit/collage.js'))return original(m,f);let s=fs.readFileSync(f,'utf8'),r=substitutions[process.env.QA_B2_CONTROL];if(!r||!s.includes(r[0]))throw Error('Control target absent');s=s.replace(r[0],r[1]);process.stderr.write('Loaded in-memory inverse: '+process.env.QA_B2_CONTROL+'\n');m._compile(s,f);};
