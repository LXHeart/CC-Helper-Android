const h=require('./h.cjs');(async()=>{let m=await h.connect();try{await h.state(m,'E06-after-method-error');await h.boundary(m,'E06-after-method-error')}finally{await m.disconnect()}})();
