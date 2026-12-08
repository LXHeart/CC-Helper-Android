from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
import shutil,json,hashlib
r=Path('/Users/LXH/claude/CC-Helper-Android');p=r/'docs/development/plans/2026-12-07-cross-app-preview'
font='/System/Library/Fonts/Hiragino Sans GB.ttc'
def f(n):return ImageFont.truetype(font,n)
def board(name,title,sub,cols,w):
 margin=32;gap=32;top=176;screen_h=round(1688*w/780);height=top+screen_h+62;width=margin*2+len(cols)*w+(len(cols)-1)*gap
 canvas=Image.new('RGB',(width,height),'#FFFFFF');d=ImageDraw.Draw(canvas)
 d.text((margin,24),title,font=f(32),fill='#16181C');d.text((margin,74),sub,font=f(18),fill='#6B7079')
 for i,(file,heading,desc) in enumerate(cols):
  x=margin+i*(w+gap);d.text((x,116),heading,font=f(23),fill='#1F52E0' if i==0 and name.startswith('schedule') else '#16181C');d.text((x,150),desc,font=f(16),fill='#6B7079')
  im=Image.open(p/file).convert('RGB').resize((w,screen_h),Image.Resampling.LANCZOS);canvas.paste(im,(x,top))
 d.text((margin,height-40),'设计原型 · 固定示例数据 · 尚未接入实际功能',font=f(16),fill='#6B7079');canvas.save(p/name)
board('schedule-comparison.png','日常安排：两种信息组织','同一批 4 条记录，同一套 CC 样式；只比较分组方式。',[
 ('schedule-date.png','A  按日期混排（推荐）','优先看哪一天需要做什么'),
 ('schedule-module.png','B  按模块分组','优先分别处理待办和物品')],540)
board('unified-feature-preview.png','工具使用与习惯回顾：统一页面体系','功能不同，导航、卡片、字体、动作和日期表达保持一致。',[
 ('tools.png','找到工具','八类现有计算能力的本地入口'),
 ('conversion.png','直接使用','填写 → 计算 → 复制结果'),
 ('habits.png','回顾记录','范围、计数与历史日历对应')],460)
shutil.copy2(r/'cc_helper_app/build/cross_app_preview/capture_test.dart',p/'capture-source.dart')
shutil.copy2('/tmp/cc-r2-global-plan-20261207/prototype-capture.log',p/'capture.log')
shutil.copy2(__file__,p/'make_boards.py')
manifest={'date':'2026-12-07','kind':'STATIC_DESIGN_PROTOTYPES','productionCodeChanged':False,'theme':'Current CC AppTokens.light + buildTheme + LineIcon; local CJK font and MaterialIcons loaded for widget-test rasterization','logicalSize':[390,844],'pixelSize':[780,1688],'deviceScreenshots':False,'businessActionsImplemented':False,'captureCases':5,'captureExitCode':0,'knownLimits':['No business interaction, navigation, persistence or phone acceptance','Light theme and default text scale only','Habit cumulative 18 days is fixed illustrative text; current-month five checkins rendered by existing calendar','Habit today-undo action is below initial viewport','Tool search/forms and schedule grouping are proposed, not implemented'],'files':{f.name:hashlib.sha256(f.read_bytes()).hexdigest() for f in p.iterdir() if f.is_file() and f.name != 'manifest.json'}}
(p/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print('Generated two comparison boards and copied source/logs; static prototypes only.')
