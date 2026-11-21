const h=require('./e.cjs');(async()=>{let m=await h.connect();try{m=await h.restore(m,'interruption-'+Date.now())}finally{await m.disconnect()}})().catch(e=>{console.error(e);process.exitCode=1})
