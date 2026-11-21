const h=require('./e.cjs');
async function arm(m,cfg){await m.evaluate(cfg=>{if(__E2.pending.length)throw Error('pending exists');__E2.counts={};__E2.cfg=cfg},cfg)}
function mixed(){let db=h.db();db.items=[null,h.item('TR19-E2-clear-item')];db.ledgerEntries=[h.ledger('TR19-E2-clear-bad-ledger','bad'),h.ledger('TR19-E2-clear-ledger')];db.weights=[h.weight('TR19-E2-clear-bad-weight','bad'),h.weight('TR19-E2-clear-weight')];return {db,tasks:[null,h.task('TR19-E2-clear-todo',h.day())]}}
async function init(m,n){let f=mixed();m=await h.init(m,n,f.db,f.tasks);h.intent(n,'fixture-extra','仅K6 prefs/corrupt/key/journal合成五原键；无真实key；按private快照恢复');await m.evaluate(keys=>{wx.setStorageSync(keys[3],'TR19-E2-corrupt-raw');wx.setStorageSync(keys[4],'TR19-E2-synthetic-key');wx.removeStorageSync(keys[5])},h.orig.map(x=>x.key));h.save('pending',{});h.save(n+'-five-original',await h.read(m));return m}
async function clear(m,scope='all'){h.intent(scope,'clear','真实设置清理行/受控系统确认；K6范围');await h.clear(m,scope);await h.settlePending(m)}
async function coldInterrupted(m,n){await h.logs(m,n+'-before-interrupt');h.intent(n,'runtime interrupt','原清理wx边界hold后cold中断，仅模拟器；保journal原件并冷读，不重放清理');m=await h.cold(m,n);h.save('pending',{});return m}
module.exports={...h,init,arm,mixed,clear,coldInterrupted};
