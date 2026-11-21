"use strict";

// IF-project-05: only a successful key enumeration proves absence.
const PRESENT = "present";
const ABSENT = "absent";
const IO_ERROR = "ioError";

// One maintenance gate shared by the two existing queues and synchronous key IO.
// Admission happens before enqueueing; closing the gate never revokes an admitted task.
let phase = "ready";
let active = 0;
let drained = null;
let views = Object.create(null);
let sessionInvalidator = null;
function setSessionInvalidator(fn){ sessionInvalidator = fn; }
function invalidate(scope){ if (sessionInvalidator) sessionInvalidator(scope); }
function isOpen(){ return phase === "ready"; }
function reason(){ return phase === "recoveryRequired" || phase === "outcomeUnknown" ? "recoveryRequired" : "busy"; }
function status(){ return { status: phase, blocked: !isOpen(), reason: isOpen() ? "" : reason() }; }
function admit(){
  if (!isOpen()) return null;
  active++;
  let released = false;
  return function(){
    if (released) return;
    released = true;
    active--;
    if (!active && drained){ const done = drained; drained = null; done(); }
  };
}
function close(next){
  phase = next;
  return active ? new Promise(function(resolve){ drained = resolve; }) : Promise.resolve();
}
function setPhase(next){ phase = next; }
function open(){ phase = "ready"; views = Object.create(null); }
function remember(key, value){ views[key] = value; }
function view(key){ return views[key] || { state: IO_ERROR }; }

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

function removeRawState(key){
  return new Promise(function(resolve){
    function verify(){
      readRaw(key).then(function(res){ resolve(res.state); });
    }
    try{
      wx.removeStorage({ key: key, success: function(){ resolve(ABSENT); }, fail: verify });
    }catch(e){ verify(); }
  });
}
function removeRaw(key){ return removeRawState(key).then(function(state){ return state === ABSENT; }); }

function sameRaw(a, b){
  if (Object.is(a, b)) return true;
  if (!a || !b || typeof a !== "object" || typeof b !== "object") return false;
  if (Array.isArray(a) !== Array.isArray(b)) return false;
  if (Object.prototype.toString.call(a) !== Object.prototype.toString.call(b)) return false;
  if (!Array.isArray(a) && Object.prototype.toString.call(a) !== "[object Object]") return false;
  const ak = Object.keys(a), bk = Object.keys(b);
  return ak.length === bk.length && ak.every(function(k){
    return Object.prototype.hasOwnProperty.call(b, k) && sameRaw(a[k], b[k]);
  });
}

module.exports = { PRESENT: PRESENT, ABSENT: ABSENT, IO_ERROR: IO_ERROR,
  readRaw: readRaw, writeRaw: writeRaw, removeRaw: removeRaw, removeRawState: removeRawState, sameRaw: sameRaw,
  isOpen: isOpen, reason: reason, status: status, admit: admit, close: close,
  setPhase: setPhase, open: open, remember: remember, view: view,
  setSessionInvalidator: setSessionInvalidator, invalidate: invalidate };
