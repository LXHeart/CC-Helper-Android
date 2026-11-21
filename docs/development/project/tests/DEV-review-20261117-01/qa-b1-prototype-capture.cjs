'use strict';
const {chromium}=require('/Users/LXH/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/playwright');
const path=require('node:path'),fs=require('node:fs');
const root=path.resolve(__dirname,'../../../../..');
(async()=>{const browser=await chromium.launch({headless:true});try{const page=await browser.newPage({viewport:{width:1100,height:1000}});await page.goto('file://'+path.join(root,'prototype/index.html'));await page.locator('#ovModulesButton').click();await page.locator('[data-act="open-module"][data-module="kit"]').click();console.log(await page.locator('#pg-kit').innerText());console.log(await page.locator('#pg-kit [data-act]').evaluateAll(es=>es.slice(0,20).map(e=>({tag:e.tagName,text:e.textContent.slice(0,80),act:e.dataset.act,id:e.dataset.id}))));await page.screenshot({path:path.join(__dirname,'qa-b1-prototype-directory.png')});}finally{await browser.close();}})().catch(e=>{console.error(e);process.exitCode=1;});
