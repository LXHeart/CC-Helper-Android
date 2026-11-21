/** P8 · 本地九宫格与长图拼接。几何判据来自 kit；有序源与解码映射驱动所有输出。 */
const kit = require("../../utils/kit.js");
const kitimg = require("../../utils/kit-img.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");
const EXPORT_MAX_W = 640;
const PREVIEW_MAX_W = 260;

Page({
  data: {
    L: {}, mode: "grid", hasImg: false, cols: 3, colOpts: [2, 3, 4],
    imgs: [], gapPx: 0, gapOpts: [0, 10, 20, 40], stitchWidth: 0,
    canvasW: 0, canvasH: 0, countText: "", sizeText: "", imageError: "",
    picking: false, decoding: false, ready: false, overflow: false, exporting: false,
    exportSummary: "", exportResults: [], progressText: ""
  },

  onLoad(options){
    this._alive = true;
    this._selection = 0;
    this._nextId = 0;
    this._decoded = Object.create(null);
    this._decoding = Object.create(null);
    this._decodeErrors = Object.create(null);
    this.setData({ L: i18n.ns("kit"), mode: (options && options.mode) || "grid" });
  },
  onReady(){ this.initCanvas(); },
  onShow(){ fmt.setNavTitle("kit.items." + (this.data.mode || "grid") + ".name"); },
  onUnload(){
    this._alive = false;
    this._selection++;
    this._batch = null;
    this.img = null;
    this._decoded = Object.create(null);
    this.canvas = null;
    this.ctx = null;
  },

  initCanvas(after){
    const self = this;
    wx.createSelectorQuery().in(this).select("#cv").fields({ node:true, size:true }).exec(function(res){
      if (!self._alive) return;
      if (!res || !res[0] || !res[0].node){ if (after) after(false); return; }
      self.canvas = res[0].node;
      self.ctx = self.canvas.getContext("2d");
      if (after) after(true);
    });
  },

  onPick(){
    if (!this._alive || this.data.exporting || this.data.picking) return;
    const self = this, many = this.data.mode === "stitch";
    const remaining = many ? 20 - this.data.imgs.length : 1;
    if (remaining <= 0) return;
    const selection = ++this._selection;
    this.setData({ picking: true, exportSummary: "", exportResults: [] });
    kitimg.pickImages(remaining).then(function(list){
      if (!self._alive || selection !== self._selection) return;
      if (!list || !list.length){ self.setData({ picking:false }); return; }
      if (!many){
        const it = list[0];
        const source = { path:it.path, w:it.w, h:it.h, fit:kit.fitWithin(it.w,it.h,kit.MAX_SIDE) };
        self.img = source;
        self.setData({ hasImg:true, picking:false, decoding:true, ready:false, imageError:"" }, function(){ self.decodeGrid(source); });
        return;
      }
      const items = list.slice(0,remaining).map(function(it){ return { id:"img-"+(++self._nextId), path:it.path, w:it.w, h:it.h }; });
      const imgs = self.data.imgs.concat(items);
      const update = { imgs:imgs, picking:false, ready:false, decoding:true, countText:i18n.fmt(self.data.L.collage.count,{n:imgs.length}) };
      self.setData(update,function(){ self.decodeAll(); });
    }).catch(function(err){
      if (!self._alive || selection !== self._selection) return;
      self.setData({ picking:false });
      if (!err || err.message !== kitimg.ERR.PICK_CANCEL) wx.showToast({title:self.data.L.toast.pickFailed,icon:"none"});
    });
  },

  decodeGrid(source){
    const self=this;
    const current=function(){ return self._alive && self.img===source; };
    const failed=function(){ if(current()) self.setData({decoding:false,ready:false,imageError:self.data.L.collage.imageInvalid}); };
    const decode=function(){
      if(!current()) return;
      kitimg.decode(self.canvas,source.path).then(function(d){
        if(!current()) return;
        source.img=d.img;
        self.setData({decoding:false,ready:true});
        self.drawGrid();
      }).catch(failed);
    };
    if(!this.canvas) this.initCanvas(function(ok){ if(ok) decode(); else failed(); });
    else decode();
  },

  decodeAll(){
    const self=this;
    const decode=function(){
      if(!self._alive) return;
      self.data.imgs.forEach(function(it){
        if(self._decoded[it.id] || self._decoding[it.id]) return;
        self._decoding[it.id]=true;
        kitimg.decode(self.canvas,it.path).then(function(d){
          if(!self._alive || !self.data.imgs.some(function(x){ return x.id===it.id; })) return;
          self._decoded[it.id]=d.img;
          delete self._decodeErrors[it.id];
        }).catch(function(){
          if(self._alive && self.data.imgs.some(function(x){ return x.id===it.id; })) self._decodeErrors[it.id]=true;
        }).then(function(){
          delete self._decoding[it.id];
          if(self._alive) self.refreshStitch();
        });
      });
      self.refreshStitch();
    };
    if(!this.canvas) this.initCanvas(function(ok){
      if(ok) decode();
      else self.setData({decoding:false,ready:false,imageError:self.data.L.collage.imageInvalid});
    });
    else decode();
  },

  onCols(e){
    if(this.data.exporting) return;
    const cols=Number(e.currentTarget.dataset.v);
    if(this.data.colOpts.indexOf(cols)<0) return;
    this.setData({cols:cols,exportSummary:"",exportResults:[]});
    this.drawGrid();
  },

  drawGrid(){
    if(!this.ctx || !this.img || !this.img.img) return;
    const w=this.img.fit.w,h=this.img.fit.h,ctx=this.ctx;
    this.canvas.width=w;this.canvas.height=h;
    ctx.clearRect(0,0,w,h);
    ctx.drawImage(this.img.img,0,0,w,h);
    const cells=kit.splitGrid(w,h,this.data.cols);
    if(cells){
      ctx.strokeStyle="rgba(255,255,255,.95)";ctx.lineWidth=2;ctx.fillStyle="rgba(0,0,0,.55)";
      cells.forEach(function(c){ ctx.strokeRect(c.x+1,c.y+1,c.w-2,c.h-2);ctx.font="bold 14px sans-serif";ctx.fillText(String(c.index),c.x+8,c.y+22); });
    }
    const scale=Math.min(1,PREVIEW_MAX_W/w);
    this.setData({canvasW:Math.max(1,Math.round(w*scale)),canvasH:Math.max(1,Math.round(h*scale))});
  },

  onGap(e){
    if(this.data.exporting) return;
    const gap=Number(e.currentTarget.dataset.v);
    if(this.data.gapOpts.indexOf(gap)<0) return;
    this.setData({gapPx:gap});this.refreshStitch();
  },
  onStitchWidth(e){
    if(this.data.exporting) return;
    const width=Number(e.detail.value);
    this._requestedWidth = Number.isFinite(width) && width > 0 ? Math.floor(width) : 0;
    this.refreshStitch();
  },
  onMove(e){
    if(this.data.exporting) return;
    const i=Number(e.currentTarget.dataset.i),dir=e.currentTarget.dataset.dir,list=this.data.imgs.slice();
    const j=dir==="up"?i-1:i+1;
    if(!Number.isInteger(i)||i<0||i>=list.length||j<0||j>=list.length) return;
    const tmp=list[i];list[i]=list[j];list[j]=tmp;
    this.setData({imgs:list});this.refreshStitch();
  },
  onRemove(e){
    if(this.data.exporting) return;
    const i=Number(e.currentTarget.dataset.i),list=this.data.imgs.slice();
    if(!Number.isInteger(i)||i<0||i>=list.length) return;
    const removed=list.splice(i,1)[0];
    delete this._decoded[removed.id];delete this._decodeErrors[removed.id];
    if(!list.length){ this.canvas=null;this.ctx=null; }
    this.setData({imgs:list,countText:i18n.fmt(this.data.L.collage.count,{n:list.length})});this.refreshStitch();
  },
  plan(){
    return kit.stitchPlan(this.data.imgs,{gap:this.data.gapPx,width:this._requestedWidth || (this.data.imgs[0] && this.data.imgs[0].w)});
  },
  refreshStitch(){
    const list=this.data.imgs,plan=this.plan(),L=this.data.L.collage;
    const ready=!!list.length && list.every(function(it){ return !!this._decoded[it.id]; },this);
    const failed=list.some(function(it){return this._decodeErrors[it.id];},this);
    const decoding=list.some(function(it){return this._decoding[it.id];},this);
    this.setData({ready:ready,decoding:decoding,imageError:failed?L.imageInvalid:"",overflow:!!(plan&&plan.overflow),
      stitchWidth:this._requestedWidth || (list[0] && list[0].w) || 0,
      sizeText:plan?i18n.fmt(L.totalHeight,{n:plan.totalHeight}):""});
    if(ready && !this.data.exporting) this.drawStitch(plan,list);
  },
  drawStitch(plan,list){
    if(!this.ctx || !plan || !list.length) return;
    // 预览和导出共用物理画布；溢出仅预览缩小，不改变8000设计像素的拦截判据。
    const scale=Math.min(1,EXPORT_MAX_W/plan.width,plan.overflow?8000/plan.totalHeight:1);
    const w=Math.max(1,Math.ceil(plan.width*scale)),h=Math.max(1,Math.ceil(plan.totalHeight*scale)),ctx=this.ctx;
    this.canvas.width=w;this.canvas.height=h;
    ctx.clearRect(0,0,w,h);ctx.fillStyle="#FFFFFF";ctx.fillRect(0,0,w,h);
    plan.parts.forEach(function(p,i){ const im=this._decoded[list[i].id];if(im) ctx.drawImage(im,0,p.top*scale,p.w*scale,p.h*scale); },this);
    const displayScale=Math.min(1,PREVIEW_MAX_W/w);
    this.setData({canvasW:Math.max(1,Math.round(w*displayScale)),canvasH:Math.max(1,Math.round(h*displayScale))});
  },

  onExport(){
    if(!this._alive || this.data.exporting || this.data.picking || !this.data.ready) return;
    if(this.data.mode==="grid"){
      const source=this.img,cells=kit.splitGrid(source.fit.w,source.fit.h,this.data.cols);
      if(!cells || cells.some(function(c){return c.w<=0 || c.h<=0;})) return;
      const batch={image:source.img,w:source.w,h:source.h,fit:source.fit,cells:cells,results:[]};
      this._batch=batch;
      this.setData({exporting:true,exportSummary:"",exportResults:[]});
      this.exportGrid(batch,0);
    } else {
      const plan=this.plan();
      if(!plan || plan.overflow) return;
      const batch={plan:plan,imgs:this.data.imgs.slice()};
      this._batch=batch;this.setData({exporting:true});this.exportStitch(batch);
    }
  },
  batchCurrent(batch){ return this._alive && this._batch===batch; },
  async saveBatchCanvas(batch, gridIndex){
    const path = await kitimg.exportWorkCanvas(this.canvas, "png", 1, gridIndex);
    try{
      if (this.batchCurrent(batch)) await kitimg.saveToAlbum(path);
    }finally{
      await kitimg.releaseWorkFile(path);
    }
  },
  exportGrid(batch,idx){
    if(!this.batchCurrent(batch)) return;
    if(idx>=batch.cells.length){this.finishGrid(batch);return;}
    const self=this,c=batch.cells[idx],ctx=this.ctx;
    this.setData({progressText:i18n.fmt(this.data.L.collage.exportProgress,{n:idx+1,total:batch.cells.length})});
    this.canvas.width=c.w;this.canvas.height=c.h;ctx.clearRect(0,0,c.w,c.h);
    // 格子使用降采样后的几何；源矩形按相同比例回到原图坐标。
    ctx.drawImage(batch.image,c.x*batch.w/batch.fit.w,c.y*batch.h/batch.fit.h,c.w*batch.w/batch.fit.w,c.h*batch.h/batch.fit.h,0,0,c.w,c.h);
    this.saveBatchCanvas(batch,c.index).then(function(){
      if(self.batchCurrent(batch)) batch.results.push({index:c.index,status:"saved",reason:""});
    }).catch(function(err){
      if(!self.batchCurrent(batch)) return;
      const reason=err && err.message===kitimg.ERR.NO_PERMISSION?kitimg.ERR.NO_PERMISSION:
        (err && err.message===kitimg.ERR.EXPORT_FAILED?kitimg.ERR.EXPORT_FAILED:kitimg.ERR.SAVE_FAILED);
      batch.results.push({index:c.index,status:"failed",reason:reason});
      if(reason===kitimg.ERR.NO_PERMISSION){
        batch.permissionDenied=true;
        batch.cells.slice(idx+1).forEach(function(cell){batch.results.push({index:cell.index,status:"unattempted",reason:kitimg.ERR.NO_PERMISSION});});
      }
    }).then(function(){
      if(!self.batchCurrent(batch)) return;
      if(batch.permissionDenied) self.finishGrid(batch);
      else self.exportGrid(batch,idx+1);
    });
  },
  finishGrid(batch){
    if(!this.batchCurrent(batch)) return;
    const L=this.data.L,counts={saved:0,failed:0,unattempted:0};
    const results=batch.results.map(function(r){
      counts[r.status]++;
      const message=r.status==="saved"?L.collage.cellSaved:r.status==="unattempted"?L.collage.cellUnattempted:
        r.reason===kitimg.ERR.NO_PERMISSION?L.toast.noPermission:r.reason===kitimg.ERR.EXPORT_FAILED?L.collage.cellExportFailed:L.toast.saveFailed;
      return {index:r.index,status:r.status,reason:r.reason,text:i18n.fmt(L.collage.cellResult,{n:r.index,result:message})};
    });
    const summary=i18n.fmt(L.collage.exportSummary,counts)+(counts.unattempted?i18n.fmt(L.collage.unattemptedSummary,{n:counts.unattempted}):"");
    this.setData({exporting:false,progressText:"",exportResults:results,exportSummary:summary});
    this._batch=null;
    this.drawGrid();
    if(batch.permissionDenied) this.permissionPrompt(summary);
    else wx.showToast({title:summary,icon:"none"});
  },
  permissionPrompt(summary){
    const self=this,L=this.data.L;
    wx.showModal({title:L.toast.noPermission,content:(summary?summary+"\n":"")+L.toast.goSetting,confirmText:L.toast.goSetting,
      success:function(res){if(res.confirm && self._alive) kitimg.openSetting();}});
  },
  exportStitch(batch){
    const self=this;
    this.drawStitch(batch.plan,batch.imgs);
    this.saveBatchCanvas(batch).then(function(){
      if(self.batchCurrent(batch)) wx.showToast({title:self.data.L.img.save,icon:"none"});
    }).catch(function(err){
      if(!self.batchCurrent(batch)) return;
      if(err && err.message===kitimg.ERR.NO_PERMISSION) self.permissionPrompt("");
      else wx.showToast({title:self.data.L.toast.saveFailed,icon:"none"});
    }).then(function(){
      if(!self.batchCurrent(batch)) return;
      self._batch=null;self.setData({exporting:false});
    });
  }
});
