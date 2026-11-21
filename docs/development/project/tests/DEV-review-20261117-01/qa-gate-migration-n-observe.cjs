// Evidence-only observer. Original execFileSync arguments, returns and thrown errors stay unchanged.
"use strict";
const fs=require("fs"), cp=require("child_process"), path=require("path");
const original=cp.execFileSync; let sequence=0;
const stem=path.join(__dirname,"qa-gate-migration-n-"+process.env.QA_DOCNUMS_RUN);
cp.execFileSync=function(file,args,options){
 const id=++sequence, base=stem+"-child-"+id;
 const meta={file,args,cwd:options&&options.cwd,stdio:options&&options.stdio,start:new Date().toISOString(),caller_pid:process.pid};
 fs.writeFileSync(base+".running.json",JSON.stringify(meta,null,2));
 try { const value=original.apply(this,arguments); meta.exit=0; fs.writeFileSync(base+".stdout",value); return value; }
 catch(e) { meta.exit=e.status; meta.signal=e.signal; meta.error_code=e.code; meta.error_message=e.message; if(e.stdout!=null)fs.writeFileSync(base+".stdout",e.stdout); if(e.stderr!=null)fs.writeFileSync(base+".stderr",e.stderr); throw e; }
 finally {meta.end=new Date().toISOString();meta.stderr_boundary=options&&Array.isArray(options.stdio)&&options.stdio[2]==="ignore"?"discarded by original tool; unavailable":"original execFileSync behavior; stderr only captured from thrown errors";fs.writeFileSync(base+".json",JSON.stringify(meta,null,2)+"\n");fs.unlinkSync(base+".running.json");}
};
