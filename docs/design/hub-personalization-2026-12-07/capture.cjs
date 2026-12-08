/* Render this independent prototype and exercise its new UI flows. */
const {chromium}=require('playwright');
const fs=require('node:fs');
const path=require('node:path');
const assert=require('node:assert/strict');
const here=__dirname;
const base=process.env.CC_UI_PREVIEW_URL||'http://127.0.0.1:8794';
const out=path.join(here,'shots');
const checks=[];
const check=(name,condition)=>{assert.ok(condition,name);checks.push(name);};
(async()=>{
 fs.mkdirSync(out,{recursive:true});
 const browser=await chromium.launch({headless:true,executablePath:'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'});
 try{
 const page=await browser.newPage({viewport:{width:1332,height:1150},deviceScaleFactor:1});
 const errors=[];page.on('pageerror',e=>errors.push(e.message));
 await page.goto(base+'/?capture=1');await page.locator('.avatar').first().waitFor();
 await page.evaluate(()=>Promise.all([...document.images].map(i=>i.decode().catch(()=>{}))));
 const box=await page.locator('#compare').boundingBox();
 await page.screenshot({path:path.join(out,'compare-abc-light.png'),clip:{x:0,y:0,width:1332,height:Math.ceil(box.y+box.height+20)}});
 await page.locator('#detail-section').screenshot({path:path.join(out,'shared-settings-light.png')});
 await page.locator('#theme-toggle').evaluate(b=>b.click());
 await page.evaluate(()=>window.scrollTo(0,0));
 await page.screenshot({path:path.join(out,'compare-abc-dark.png'),clip:{x:0,y:0,width:1332,height:Math.ceil(box.y+box.height+20)}});
 await page.locator('#detail-section').screenshot({path:path.join(out,'shared-settings-dark.png')});
 for(const layout of ['A','B','C']){
  await page.goto(`${base}/?solo=${layout}&tab=ledger`);
  const phone=page.locator('#phone-'+layout);
  const tabs=phone.locator('[role=tab]');
  check(layout+' has 9 tabs',await tabs.count()===9);
  check(layout+' settings last',await tabs.last().getAttribute('data-tab')==='settings');
  for(const id of ['schedule','tools','items','ledger','todo','weight','notes','habits','settings']){
   await phone.locator(`[data-tab="${id}"]`).click();
   check(`${layout} ${id} directly switches content`,await phone.locator(`[data-tab="${id}"]`).getAttribute('aria-selected')==='true'&&await phone.locator('.content').innerText()!== '');
  }
 }
 await page.goto(base+'/?solo=A&tab=settings');
 const phone=page.locator('#phone-A');
 await phone.locator('[data-action=personal]').last().click();
 await phone.screenshot({path:path.join(out,'personalization-default.png')});
 const current=await phone.locator('.preview-cell .avatar').nth(1).getAttribute('src');
 await phone.locator('[data-action=choose-icon]').click();
 await phone.locator('[data-asset=word]').click();
 await phone.screenshot({path:path.join(out,'choose-icon-preview.png')});
 await phone.locator('[data-action=close-sheet]').first().click();
 check('cancel image preview leaves icon unchanged',await phone.locator('.preview-cell .avatar').nth(1).getAttribute('src')===current);
 await phone.locator('[data-action=choose-icon]').click();
 await phone.locator('[data-asset=word]').click();
 await phone.locator('[data-action=apply-asset]').click();
 const images=phone.locator('.preview-cell .avatar');
 check('avatar and top icon can differ',await images.nth(0).getAttribute('src')!==await images.nth(1).getAttribute('src'));
 check('independent icon disables sync',await phone.locator('[role=switch]').getAttribute('aria-checked')==='false');
 await page.waitForTimeout(2600);
 await phone.screenshot({path:path.join(out,'personalization-independent.png')});
 await phone.locator('[data-action=sync]').click();
 check('sync makes images equal',await images.nth(0).getAttribute('src')===await images.nth(1).getAttribute('src'));
 await phone.locator('[data-action=back]').click();
 await phone.locator('[data-action=haptic]').click();
 await phone.locator('[data-strength="0"]').click();
 check('haptics off disables preview',await phone.locator('[data-action=try-haptic]').isDisabled());
 for(const level of [1,2,3]){await phone.locator(`[data-strength="${level}"]`).click();check('haptic level '+level,await phone.locator(`[data-strength="${level}"]`).getAttribute('aria-pressed')==='true');}
 await phone.locator('[data-strength="2"]').click();
 await phone.screenshot({path:path.join(out,'haptic-settings.png')});
 await phone.locator('[data-action=chat]').click();
 await phone.locator('[data-action=hold]').click();
 check('short tap does not record',await phone.locator('.record-overlay').count()===0);
 const holdBox=await phone.locator('[data-action=hold]').boundingBox();
 await page.mouse.move(holdBox.x+holdBox.width/2,holdBox.y+holdBox.height/2);
 await page.mouse.down();await page.waitForTimeout(550);
 check('long hold shows recording overlay',await phone.locator('.record-overlay').count()===1);
 await phone.screenshot({path:path.join(out,'voice-hold-feedback.png')});
 await page.mouse.move(holdBox.x+holdBox.width/2,holdBox.y-100);
 check('drag up shows cancel state',(await phone.locator('.record-overlay h3').innerText())==='松开取消');
 await page.mouse.up();check('release exits recording',await phone.locator('.record-overlay').count()===0);
 await phone.locator('[data-action=open-hub]').click();
 await phone.locator('[data-action=share]').click();
 check('share body exactly matches user text',await phone.locator('.share-preview strong').innerText()==='CC--personal agent');
 await page.waitForTimeout(2600);await phone.screenshot({path:path.join(out,'share-exact-text.png')});
 await phone.locator('[data-action=close-sheet]').last().click();
 check('share cancel closes sheet',await phone.locator('[role=dialog]').count()===0);
 for(const width of [320,390]){
  await page.setViewportSize({width,height:844});
  for(const layout of ['A','B','C']){
   await page.goto(`${base}/?solo=${layout}&theme=dark&tab=ledger`);
   const result=await page.locator('#phone-'+layout).evaluate(el=>({width:el.getBoundingClientRect().width,content:el.querySelector('.content').clientWidth,scroll:el.querySelector('.content').scrollWidth}));
   check(`${layout} ${width}px no horizontal content overflow`,result.scroll<=result.content+1&&result.width<=width);
  }
 }
 check('no browser script errors',errors.length===0);
 fs.writeFileSync(path.join(here,'verification.json'),JSON.stringify({status:'PASS',scope:'Independent HTML prototype; no Flutter or physical haptic acceptance',checks:checks.length,passed:checks,errors},null,2)+'\n');
 console.log(JSON.stringify({status:'PASS',checks:checks.length,output:out}));
 }finally{await browser.close();}
})().catch(error=>{console.error(error);process.exit(1);});
