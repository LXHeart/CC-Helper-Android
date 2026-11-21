const fs=require('fs'),path=require('path'),Module=require('module');
const root=path.resolve(__dirname,'../../../../..');
const original=Module._extensions['.js'];
Module._extensions['.js']=function(m,file){const rel=path.relative(root,file),before=path.join(__dirname,'mini-a3-before',rel); if(rel.startsWith('miniprogram/')&&fs.existsSync(before))return m._compile(fs.readFileSync(before,'utf8'),file); return original(m,file);};
