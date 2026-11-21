'use strict';
const fs = require('node:fs'), path = require('node:path'), os = require('node:os');
const assert = require('node:assert/strict'), cp = require('node:child_process'), Module = require('node:module');
const root = process.cwd(), mode = process.argv[2], arg = process.argv[3];
if (mode === 'mini') {
  const file = path.join(root,'tools/minicheck.js'), prefix = arg;
  const source = fs.readFileSync(process.argv[4] || file,'utf8');
  const signature = 'function check(name, fn){';
  assert.equal(source.split(signature).length,2);
  const filtered = source.replace(signature,signature+' if (!name.startsWith('+JSON.stringify(prefix)+')) return;');
  const mod = new Module(file,module); mod.filename = file; mod.paths = Module._nodeModulePaths(path.dirname(file));
  mod._compile(filtered,file);
} else if (mode === 'docs') {
  const registry = require(path.join(root,'tools/docnums.js'));
  const matches = registry.REGISTRY.filter(entry => entry.doc === 'README.md' && entry.label === 'L1 单测条数（目录树）' && entry.measure === 'countL1Tests');
  assert.equal(matches.length,1); const result = registry.compareEntry(matches[0],{});
  console.log(JSON.stringify(result)); assert.ok(result.ok,result.why);
} else if (mode === 'routes') {
  (async () => {
    const {harness,fixture} = require(path.join(root,'miniprogram/tests/_review-a1-fixture.cjs'));
    const rows = [];
    for (const [entry, ids] of [['pages/overview/index',[]],['pages/kit/img',[]],['pages/overview/index',['a1']],['pages/overview/index',['b2']]]) {
      const h = harness(), urls = [];
      try {
        h.w.getLaunchOptionsSync = () => ({path:entry});
        h.w.reLaunch = h.w.navigateTo = options => urls.push(options.url);
        const result = await h.seed(fixture({items:ids.map(id=>({id,name:id,cat:'c_food'}))}));
        assert.deepEqual(result.db.items.map(item=>item.id),ids);
        rows.push(urls);
      } finally { h.stop(); }
    }
    console.log('routes='+JSON.stringify(rows));
    assert.deepEqual(rows,[[],[],[],[]],'cold launch must keep pages[0] for every input');
  })().catch(error=>{ console.error(error); process.exitCode=1; });
} else {
  const sandbox = fs.mkdtempSync(path.join(os.tmpdir(),'qa-13-'));
  const sha = bytes => require('node:crypto').createHash('sha256').update(bytes).digest('hex');
  const coreFiles = JSON.parse(fs.readFileSync(path.join(__dirname,'mini-ux-source-baseline.json'))).files;
  for (const entry of coreFiles) assert.equal(sha(fs.readFileSync(path.join(root,entry.path))),entry.sha256,entry.path);
  for (const name of ['tools','miniprogram','prototype','config','docs/requirements','docs/testing','README.md','.gitignore','project.config.json','package.json']) {
    fs.cpSync(path.join(root,name),path.join(sandbox,name),{recursive:true});
  }
  const mini = (prefix,reason) => ({args:[__filename,'mini',prefix],reason});
  const unit = (file,pattern,reason) => ({args:['--test','--test-reporter=tap','--test-name-pattern='+pattern,'miniprogram/tests/'+file+'.test.js'],reason});
  const landing = '冷启动落点恒定', routes = (rows) => ({args:[__filename,'routes'],reason:'routes='+JSON.stringify(rows)});
  const specs = {
    M171:[mini('save(DB, quiet)','fail 分支里没有 console.warn')],
    M174:[mini('「清空全部数据」**同时删除','clearAll() 必须成功并实际删除 _corrupted 副本'),unit('storage','同时删掉.*corrupted','损坏副本必须一起删'),unit('review-a2-protocol','original delete failure corrupted','not ok')],
    M176:[mini('主键用 wx.setStorage','storage.js 出现 wx.getStorageSync')],
    M178:[mini(landing,'用了 getLaunchOptionsSync'),routes([[],['/pages/kit/img'],[],[]])],
    M185:[mini(landing,'出现了冷启动跳转'),routes([[],[],['/pages/home/index'],['/pages/home/index']])],
    M186:[mini(landing,'出现了冷启动跳转'),routes([[],[],['/pages/detail/index?id=a1'],['/pages/detail/index?id=b2']])],
    M218:[unit('storage','默认分类保留','清空后**默认分类必须保留**')],
    M297:[mini('零云函数：全仓','app.js 出现 wx.cloud')],
    M338:[{args:[__filename,'docs'],reason:'文档写 **1**，实测 **'}],
    M390:[mini('r42 · 二期第二批（证件照族）','img.js 仍用「initCanvas 后直接 return」')],
    M644:[unit('review-a3-02-intent','TC003-02 note (cleared|whitespace|existing|untouched)','candidate note')],
    M657:[mini('r62 · 记账首页必须在','dbBroken() 必须读 app.globalData.corrupted'),unit('review-a1-pages','TC-review-010 ledger/index error','must reach page error branch')],
    M658:[unit('todo-store','读盘\\*\\*正常|存储坏了|版本不认识 → 一条|空库（键不存在）','存储坏了 → 一条都不许写')]
  };
  const legacy = process.argv[2] && path.resolve(process.argv[2]);
  function run(label,cmd,want,match) {
    console.log('\n'+label+' '+JSON.stringify(cmd));
    const result = cp.spawnSync(process.execPath,cmd,{cwd:sandbox,encoding:'utf8',timeout:120000,maxBuffer:16*1024*1024});
    const out = result.stdout || '', err = result.stderr || '';
    process.stdout.write(out); process.stdout.write(err);
    console.log(label+' exit='+result.status+' signal='+result.signal);
    assert.equal(result.status,want,label); assert.ok((out+err).includes(match),label+' missing: '+match);
    if (cmd[1] === 'mini') assert.equal((out.match(/^  [✓✗] /gm)||[]).length,1,label+' selection');
    if (cmd[0] === '--test') assert.match(out,/^# tests [1-9]\d*$/m);
    return out;
  }
  console.log('start='+new Date().toISOString()+' node='+process.version+' temp='+sandbox+' production='+coreFiles.length);
  const get = name=>fs.readFileSync(path.join(sandbox,name));
  const measures = new Map();
  try {
    const output = path.join(sandbox,'export.json'), fd = fs.openSync(output,'w');
    try { cp.execFileSync(process.execPath,['tools/mutation-check.js'],{cwd:sandbox,env:{...process.env,MUTATION_EXPORT:'1'},stdio:['ignore',fd,'pipe']}); }
    finally { fs.closeSync(fd); }
    const list = JSON.parse(fs.readFileSync(output,'utf8').trim().slice('__MUTATION_EXPORT__'.length));
    for (const [id,checks] of Object.entries(specs)) for (const check of checks) {
      const key = JSON.stringify(check.args); if (measures.has(key)) continue;
      const match = check.args[1] === 'mini' ? '  ✓ ' : check.args[1] === 'routes' ? 'routes=[[],[],[],[]]' : check.args[1] === 'docs' ? '"ok":true' : '# fail 0';
      measures.set(key,run('BASE-'+id,check.args,0,match));
    }
    const count = JSON.parse(measures.get(JSON.stringify(specs.M338[0].args)).trim()).measured;
    for (const [id,checks] of Object.entries(specs)) {
      const entries = list.filter(m=>m.id===id); assert.equal(entries.length,1,id);
      const {file,from,to} = entries[0], original = get(file).toString(), anchor = from.replace('__L1_TESTS__',String(count));
      assert.equal(original.split(anchor).length,2,id); const mutated=original.replace(anchor,()=>to);
      assert.notEqual(mutated,original,id); console.log(id+' file='+file+' original='+sha(original)+' variant='+sha(mutated));
      fs.writeFileSync(path.join(sandbox,file),mutated);
      try {
        if (id==='M174' && legacy) run('LEGACY-M174',[...checks[0].args,legacy],0,'  ✓ ');
        for (const check of checks) run(id,check.args,1,check.reason);
        console.log('TARGET KILLED '+id);
      } finally { fs.writeFileSync(path.join(sandbox,file),original); }
    }
    console.log('COMPLETE targets='+Object.keys(specs).length+' baseline_commands='+measures.size+' end='+new Date().toISOString());
  } finally { fs.rmSync(sandbox,{recursive:true,force:true}); }
}
