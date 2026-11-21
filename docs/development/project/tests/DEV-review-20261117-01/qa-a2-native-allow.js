function(){var s=getApp()._qaA2;if(!s||s.pending)throw Error('fixture not settled');s.failRestore=false;return {faultDisabled:true,pending:s.pending};}
