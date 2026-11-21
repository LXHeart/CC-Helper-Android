const active = new Set();
let serial = 0;

function directory(){
  if (!wx.env || !wx.env.USER_DATA_PATH) throw new Error("workDirectoryUnavailable");
  return wx.env.USER_DATA_PATH + "/cc-helper-work";
}

function reserve(extension){
  const fs = wx.getFileSystemManager();
  const dir = directory();
  if (typeof fs.unlink !== "function") throw new Error("workCleanupUnavailable");
  try{ fs.accessSync(dir); }catch(error){ fs.mkdirSync(dir, true); }
  const path = dir + "/work-" + Date.now() + "-" + (++serial) + "-" + Math.random().toString(36).slice(2) + "." + extension;
  active.add(path);
  return path;
}

function remove(path){
  return new Promise(function(resolve){
    function failed(error){
      if (!/no such file|not found|ENOENT/i.test(error && error.errMsg || "")) console.warn("workFileCleanupUnconfirmed");
      resolve();
    }
    try{ wx.getFileSystemManager().unlink({ filePath: path, success: resolve, fail: failed }); }
    catch(error){ failed(error); }
  });
}

function release(path){
  if (!active.delete(path)) return Promise.resolve();
  return remove(path);
}

function cleanPreviousRun(){
  try{
    const dir = directory();
    wx.getFileSystemManager().readdir({ dirPath: dir, success: function(result){
      result.files.forEach(function(name){
        if (!/^work-\d+-\d+-[a-z0-9]*\.(json|jpg|png|webp)$/.test(name)) return;
        const path = dir + "/" + name;
        if (!active.has(path)) remove(path);
      });
    } });
  }catch(error){}
}

module.exports = { reserve, release, cleanPreviousRun };
