/**
 * 百宝箱 · 图片管线（**wx 侧**， impure）
 * ============================================================================
 * ⚠️ **本文件是 impure**（用 wx.*）→ **不可裸 require 进 L1 单测**；
 *   纯几何 / 换算 / BMI / 日期在 `utils/kit.js`（L1 层，可裸 require）。
 *
 * ⚠️ **图片全程本地**（prd.md KIT-B4 / F02-B1）：
 *   本文件**零 `wx.request` / 零 `wx.uploadFile` / 不调用识别通道**
 *   → 用户的图片不会离开设备（A5 断言扫 `miniprogram/**`）。
 *
 * ⚠️ **失败必须分类**（F02-B7）：「相册权限被拒」与「系统保存失败」是**两件事** →
 *   两种错误码分开抛，页面用**不同的 i18n 文案**（不得相同）。
 *
 * ⚠️ **不申请相册读取权限**（F02-B10）：选图走系统选择器（`wx.chooseMedia`）。
 * ⚠️ **相册写入权限只在用户点保存时申请**（F02-B9）→ 不在页面加载时申请。
 */
"use strict";

/** 失败码（页面据此选文案；**页面层不得自己猜**）。 */
const ERR = {
  PICK_CANCEL: "pickCancel",
  PICK_FAILED: "pickFailed",
  DECODE_FAILED: "decodeFailed",
  UNSUPPORTED: "unsupported",
  NO_PERMISSION: "noPermission",
  EXPORT_FAILED: "exportFailed",
  SAVE_FAILED: "saveFailed"
};

/**
 * 选图（系统选择器；**不申请相册读取权限**）。
 * @param {number} count 最多可选几张（1 = 单选）
 * @returns {Promise<{path:string,w:number,h:number}[]>}
 */
function pickImages(count){
  return new Promise(function(resolve, reject){
    wx.chooseMedia({
      count: count || 1,
      mediaType: ["image"],
      sourceType: ["album", "camera"],
      success: function(res){
        const files = (res.tempFiles || []).map(function(f){ return f.tempFilePath; }).filter(Boolean);
        if (!files.length){ reject(new Error(ERR.PICK_CANCEL)); return; }
        Promise.all(files.map(function(p){ return getImageInfo(p); }))
          .then(resolve)
          .catch(function(){ reject(new Error(ERR.PICK_FAILED)); });
      },
      fail: function(){
        // ⚠️ **用户主动取消不是错误** → 页面据此静默回到空态，不弹任何提示（F02 异常边界①）。
        reject(new Error(ERR.PICK_CANCEL));
      }
    });
  });
}

/** 取图片宽高（不下载到内存）。 */
function getImageInfo(path){
  return new Promise(function(resolve, reject){
    wx.getImageInfo({
      src: path,
      success: function(info){
        if (!info || !info.width || !info.height){ reject(new Error(ERR.DECODE_FAILED)); return; }
        resolve({ path: path, w: info.width, h: info.height });
      },
      fail: function(){ reject(new Error(ERR.DECODE_FAILED)); }
    });
  });
}

/**
 * 解码成可绘制对象（**用 canvas 2d 的 createImage**，不用 `wx.createImage`）。
 * @param {Object} canvas 2d canvas 节点
 * @param {string} path 临时文件路径
 * @returns {Promise<{img:Object,w:number,h:number}>}
 */
function decode(canvas, path){
  return new Promise(function(resolve, reject){
    if (!canvas || !canvas.createImage){ reject(new Error(ERR.DECODE_FAILED)); return; }
    const img = canvas.createImage();
    img.onload = function(){
      const w = img.width || 0, h = img.height || 0;
      if (!w || !h){ reject(new Error(ERR.DECODE_FAILED)); return; }
      resolve({ img: img, w: w, h: h });
    };
    img.onerror = function(){ reject(new Error(ERR.UNSUPPORTED)); };
    img.src = path;
  });
}

/**
 * 导出画布 → 临时文件。
 * @param {Object} canvas 2d canvas 节点
 * @param {string} fmt jpg / png / webp
 * @param {number} quality 0~1
 * @returns {Promise<string>} 临时文件路径
 */
function exportCanvas(canvas, fmt, quality){
  return new Promise(function(resolve, reject){
    if (!canvas){ reject(new Error(ERR.EXPORT_FAILED)); return; }
    wx.canvasToTempFilePath({
      canvas: canvas,
      // 使用默认完整源区域；源裁切尺寸不能用逻辑像素宽高代替页面显示坐标。
      destWidth: canvas.width, destHeight: canvas.height,
      fileType: fmt === "jpg" ? "jpg" : (fmt === "png" ? "png" : "webp"),
      quality: typeof quality === "number" ? quality : 0.92,
      success: function(res){
        if (!res || !res.tempFilePath){ reject(new Error(ERR.EXPORT_FAILED)); return; }
        resolve(res.tempFilePath);
      },
      fail: function(){ reject(new Error(ERR.EXPORT_FAILED)); }
    });
  });
}

/**
 * 保存到相册。
 * ⚠️ **权限被拒**与**系统保存失败**必须分开（F02-B7）→ 两种错误码不同。
 * ⚠️ **只在用户点保存时调用**（F02-B9）→ 不在页面加载时调用。
 * @returns {Promise<string>} 临时文件路径
 */
function saveToAlbum(tempPath){
  return new Promise(function(resolve, reject){
    if (!tempPath){ reject(new Error(ERR.SAVE_FAILED)); return; }
    wx.saveImageToPhotosAlbum({
      filePath: tempPath,
      success: function(){ resolve(tempPath); },
      fail: function(err){
        const msg = (err && err.errMsg) || "";
        // ⚠️ 权限被拒（用户拒绝 / 之前拒绝过）→ 单独一类，页面要给「去设置」引导。
        if (msg.indexOf("auth deny") >= 0 || msg.indexOf("authorize:fail") >= 0){
          reject(new Error(ERR.NO_PERMISSION));
          return;
        }
        reject(new Error(ERR.SAVE_FAILED));
      }
    });
  });
}

/** 打开设置页（相册权限被拒时的引导）。 */
function openSetting(){
  try{ wx.openSetting({}); }catch(e){}
}

/**
 * 读像素（RGBA，行优先）。
 * ⚠️ **只在证件照目标尺寸（≈12 万像素）上读** —— 原图动辄 1200 万像素，
 *   纯 JS 逐像素处理会卡住界面（→ 先缩放到目标尺寸再换底色）。
 * @param {Object} ctx 2d canvas 的 context
 * @param {number} w @param {number} h
 * @returns {?{data:Uint8ClampedArray,w:number,h:number}} 读失败返回 null
 */
function readPixels(ctx, w, h){
  if (!ctx || !ctx.getImageData || !w || !h) return null;
  try{
    const d = ctx.getImageData(0, 0, w, h);
    if (!d || !d.data) return null;
    return { data: d.data, w: w, h: h };
  }catch(e){ return null; }
}

/**
 * 写像素（把 L1 算好的 RGBA 写回画布）。
 * @returns {boolean} 是否写成功
 */
function writePixels(ctx, data, w, h){
  if (!ctx || !ctx.putImageData || !data || !w || !h) return false;
  try{
    ctx.putImageData(new ImageData(data, w, h), 0, 0);
    return true;
  }catch(e){
    // ⚠️ 部分基础库没有全局 ImageData → 退回 ctx.createImageData 填值。
    try{
      const id = ctx.createImageData(w, h);
      id.data.set(data);
      ctx.putImageData(id, 0, 0);
      return true;
    }catch(e2){ return false; }
  }
}

/**
 * 把图片**裁切**绘制到画布的指定矩形（不拉伸 —— 证件照不能变形）。
 * @param {Object} ctx @param {Object} img 已解码的 image
 * @param {number} dx @param {number} dy @param {number} dw @param {number} dh
 * @param {{sx:number,sy:number,sw:number,sh:number}} rect 源图上的裁切区
 */
function drawCropped(ctx, img, dx, dy, dw, dh, rect){
  if (!ctx || !img || !rect) return false;
  ctx.drawImage(img, rect.sx, rect.sy, rect.sw, rect.sh, dx, dy, dw, dh);
  return true;
}

const workFiles = require("./work-files.js");

async function exportWorkCanvas(canvas, format, quality, gridIndex){
  const tmp = await exportCanvas(canvas, format, quality);
  const fs = wx.getFileSystemManager();
  if (typeof fs.saveFile !== "function") return tmp;
  let path;
  try{
    path = workFiles.reserve(format, gridIndex);
    await new Promise(function(resolve, reject){
      fs.saveFile({ tempFilePath: tmp, filePath: path, success: function(result){
        if (result.savedFilePath === path) resolve();
        else reject(new Error(ERR.EXPORT_FAILED));
      }, fail: reject });
    });
    return path;
  }catch(error){
    await workFiles.release(path);
    throw new Error(ERR.EXPORT_FAILED);
  }
}

module.exports = {
  ERR: ERR,
  pickImages: pickImages,
  getImageInfo: getImageInfo,
  decode: decode,
  exportCanvas: exportCanvas,
  exportWorkCanvas: exportWorkCanvas,
  releaseWorkFile: workFiles.release,
  saveToAlbum: saveToAlbum,
  openSetting: openSetting,
  readPixels: readPixels,
  writePixels: writePixels,
  drawCropped: drawCropped
};
