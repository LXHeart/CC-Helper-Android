"use strict";

// IF-project-05: only a successful key enumeration proves absence.
const PRESENT = "present";
const ABSENT = "absent";
const IO_ERROR = "ioError";

function readRaw(key){
  return new Promise(function(resolve){
    function verifyAbsence(){
      try{
        wx.getStorageInfo({
          success: function(res){
            const absent = res && Array.isArray(res.keys) && res.keys.indexOf(key) < 0;
            resolve({ state: absent ? ABSENT : IO_ERROR });
          },
          fail: function(){ resolve({ state: IO_ERROR }); }
        });
      }catch(e){ resolve({ state: IO_ERROR }); }
    }
    try{
      wx.getStorage({
        key: key,
        success: function(res){ resolve({ state: PRESENT, raw: res && res.data }); },
        fail: verifyAbsence
      });
    }catch(e){ verifyAbsence(); }
  });
}

function writeRaw(key, value){
  return new Promise(function(resolve){
    try{
      wx.setStorage({ key: key, data: value,
        success: function(){ resolve(true); }, fail: function(){ resolve(false); } });
    }catch(e){ resolve(false); }
  });
}

function removeRaw(key){
  return new Promise(function(resolve){
    function verify(){
      readRaw(key).then(function(res){ resolve(res.state === ABSENT); });
    }
    try{
      wx.removeStorage({ key: key, success: function(){ resolve(true); }, fail: verify });
    }catch(e){ verify(); }
  });
}

function sameRaw(a, b){
  if (a === b) return true;
  if (!a || !b || typeof a !== "object" || typeof b !== "object") return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  const ak = Object.keys(a), bk = Object.keys(b);
  return ak.length === bk.length && ak.every(function(k){
    return Object.prototype.hasOwnProperty.call(b, k) && sameRaw(a[k], b[k]);
  });
}

module.exports = { PRESENT: PRESENT, ABSENT: ABSENT, IO_ERROR: IO_ERROR,
  readRaw: readRaw, writeRaw: writeRaw, removeRaw: removeRaw, sameRaw: sameRaw };
