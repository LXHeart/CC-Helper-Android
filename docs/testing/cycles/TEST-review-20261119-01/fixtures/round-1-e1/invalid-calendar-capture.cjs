const h=require('./e.cjs');(async()=>{let m=await h.connect();try{await h.shot(m,'TC045-e1-invalid-calendar-V02');m=await h.restore(m,'TC045-e1-invalid-a1');}finally{await m.disconnect()}})()
