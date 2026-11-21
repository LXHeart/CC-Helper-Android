const h=require('./b.cjs');(async()=>{let m=await h.connect();try{await h.state(m,process.argv[2]+'-unknown-query');m=await h.restore(m,process.argv[2]);}finally{await m.disconnect()}})()
