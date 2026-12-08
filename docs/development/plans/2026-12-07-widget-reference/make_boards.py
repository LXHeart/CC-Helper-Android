from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import shutil

repo = Path(__file__).resolve().parents[4]
out = Path(__file__).resolve().parent
def font(size):
    return ImageFont.truetype('/System/Library/Fonts/Hiragino Sans GB.ttc', size)

for theme in ['light', 'dark']:
    board = Image.new('RGB', (1264, 1440), '#FFFFFF')
    draw = ImageDraw.Draw(board)
    draw.text((32, 25), 'CC 桌面小组件：两种组合方式', font=font(30), fill='#16181C')
    draw.text((32, 72), '功能与示例数据相同 · 使用项目现有主题和图标 · 尚未实现', font=font(18), fill='#6B7079')
    for x, name, title, sub in [
        (32, 'modular', 'A  独立卡片（推荐）', '各自选择内容，可以只放需要的组件'),
        (664, 'combined', 'B  综合概览', '安排、习惯、支出合并，占用一整块桌面'),
    ]:
        draw.text((x, 121), title, font=font(25), fill='#16181C')
        draw.text((x, 160), sub, font=font(17), fill='#6B7079')
        screen = Image.open(out / f'{name}-{theme}.png').convert('RGB').resize((568, 1136), Image.Resampling.LANCZOS)
        board.paste(screen, (x, 198))
    draw.text((32, 1360), '两版均保留完成/打卡；分组默认跟随应用，也可按组件独立设置。', font=font(18), fill='#16181C')
    draw.text((32, 1396), '“工具”入口需先接通应用内直接工具页；并非当前已交付能力。', font=font(17), fill='#6B7079')
    board.save(out / f'comparison-{theme}.png')

shutil.copy2(repo / 'cc_helper_app/build/widget_reference_preview/capture_test.dart', out / 'capture-source.dart')
shutil.copy2('/tmp/cc-widget-preview-capture.log', out / 'capture.log')
print('Created light/dark comparison boards from four static Flutter captures.')
