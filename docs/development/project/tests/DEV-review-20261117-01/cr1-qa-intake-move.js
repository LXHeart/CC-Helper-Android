function(){
  const app=getApp();
  if(app.__qaCr1Move) throw Error("pre-existing experiment");
  const fs=wx.getFileSystemManager();
  const target=wx.env.USER_DATA_PATH+"/qa-cr1-move-"+Date.now()+".png";
  const state={steps:[],target:target,done:false};
  app.__qaCr1Move=state;
  const describe=error=>String(error && (error.errMsg||error.message)||error);
  function check(filePath){
    try { fs.accessSync(filePath); return {exists:true,bytes:fs.statSync(filePath).size}; }
    catch(error){ return {error:describe(error)}; }
  }
  function finish(step,detail){
    state.steps.push({step:step,detail:detail});
    state.done=true;
  }
  try{
    const previous=check(target);
    state.steps.push({step:"target-before",detail:previous});
    if(!/no such file|not exist|ENOENT/i.test(previous.error||"")) throw Error("target absence unconfirmed");
    const canvas=wx.createOffscreenCanvas({type:"2d",width:53,height:37});
    canvas.width=53;
    canvas.height=37;
    const context=canvas.getContext("2d");
    context.fillStyle="#63224e";
    context.fillRect(0,0,53,37);
    context.fillStyle="#eea831";
    context.fillRect(9,7,21,16);
    wx.canvasToTempFilePath({canvas:canvas,fileType:"png",success:function(res){
      const tmp=res.tempFilePath;
      state.tmp=tmp;
      state.steps.push({step:"canvas-result",detail:check(tmp)});
      fs.saveFile({tempFilePath:tmp,filePath:target,success:function(result){
        state.steps.push({step:"save-success",returned:result.savedFilePath,source:check(tmp),destination:check(target)});
        fs.unlink({filePath:target,success:function(){finish("unlink-success",check(target));},
          fail:function(error){finish("unlink-failed",{error:describe(error),destination:check(target)});}});
      },fail:function(error){finish("save-failed",{error:describe(error),source:check(tmp),destination:check(target)});}});
    },fail:function(error){finish("canvas-failed",describe(error));}});
  }catch(error){finish("setup-failed",describe(error));}
  return {started:true,target:target};
}
