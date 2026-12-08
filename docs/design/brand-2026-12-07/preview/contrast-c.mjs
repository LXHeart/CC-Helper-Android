// 方向 C 对比度实算（WCAG 2.1 相对亮度公式）。用法：node contrast-c.mjs
// 阈值：正文类文字 >= 4.5；装饰性图形 / 占位符 >= 3（仅记录，不作正文要求）。
var THEMES = {
  light: {
    bg: '#F5F6F8', card: '#FFFFFF', block: '#F3F4F6', block2: '#EAECEF', text: '#16181C', text2: '#2E3138',
    sub: '#6B7079', faint: '#878C95', blue: '#2563EB', 'blue-d': '#1F52E0', 'blue-bg': '#EAF1FF',
    danger: '#C62828', 'danger-bg': '#FDECEC', warn: '#9A5B00', 'warn-bg': '#FFF3DE', ok: '#0F7A4C', 'ok-bg': '#E7F6EE',
    'glow-blue': '#236EE8', 'cancel-bg': '#FFE7E5', 'cancel-fg': '#C62828',
    'menu-bg': '#424242', 'menu-badge': '#555555', 'menu-red': '#FF8F80',
    'wall-lo': '#C9D8F5', 'wall-hi': '#F3E9E4',
    'accent-1': '#3F8265', 'accent-bg-1': '#E8F2EC', 'accent-3': '#2B2B82', 'accent-bg-3': '#E9E9F1',
    'accent-4': '#66658E', 'accent-bg-4': '#F1EEE9', 'accent-5': '#955D98', 'accent-bg-5': '#EFEBEF',
    'accent-6': '#823553', 'accent-bg-6': '#F4EBEF', 'accent-7': '#597B32', 'accent-bg-7': '#ECF1E3'
  },
  dark: {
    bg: '#0E0F12', card: '#1A1C20', block: '#1D1F24', block2: '#272A31', text: '#F3F4F6', text2: '#D7DAE0',
    sub: '#8B909A', faint: '#6E737D', blue: '#2563EB', 'blue-d': '#9DBBFF', 'blue-bg': '#1A2645',
    danger: '#FF7A7E', 'danger-bg': '#3A1E20', warn: '#FFC65C', 'warn-bg': '#3A2F14', ok: '#5BE39A', 'ok-bg': '#14301F',
    'glow-blue': '#236EE8', 'cancel-bg': '#3A1E20', 'cancel-fg': '#FF7A7E',
    'menu-bg': '#424242', 'menu-badge': '#555555', 'menu-red': '#FF8F80',
    'wall-lo': '#15171C', 'wall-hi': '#221C1A',
    'accent-1': '#3E9A6A', 'accent-bg-1': '#1A241E', 'accent-3': '#9E7DCC', 'accent-bg-3': '#1B1B2B',
    'accent-4': '#C9A05E', 'accent-bg-4': '#241F18', 'accent-5': '#CE9BCF', 'accent-bg-5': '#231B23',
    'accent-6': '#C85F88', 'accent-bg-6': '#301A22', 'accent-7': '#7FBC38', 'accent-bg-7': '#1D2313'
  }
};
var PAIRS = [
  ['正文 / 页面底', 'text', 'bg', 4.5],
  ['正文 / 卡片', 'text', 'card', 4.5],
  ['正文 / 消息块', 'text', 'block', 4.5],
  ['强调正文 / 卡片', 'text2', 'card', 4.5],
  ['强调正文 / 次级块（已打卡按钮）', 'text2', 'block2', 4.5],
  ['次文字 / 页面底', 'sub', 'bg', 4.5],
  ['次文字 / 卡片', 'sub', 'card', 4.5],
  ['次文字 / 消息块', 'sub', 'block', 4.5],
  ['强调蓝文字 / 页面底', 'blue-d', 'bg', 4.5],
  ['强调蓝文字 / 卡片', 'blue-d', 'card', 4.5],
  ['动作胶囊字 / 品牌染底', 'blue-d', 'blue-bg', 4.5],
  ['正文 / 品牌染底', 'text', 'blue-bg', 4.5],
  ['白字 / 主色实底', '#FFFFFF', 'blue', 4.5],
  ['白字 / 录音光晕蓝（语音提示）', '#FFFFFF', 'glow-blue', 4.5],
  ['红字 / 取消态淡粉底（语音提示）', 'cancel-fg', 'cancel-bg', 4.5],
  ['危险字 / 卡片', 'danger', 'card', 4.5],
  ['危险字 / 危险底', 'danger', 'danger-bg', 4.5],
  ['警告字 / 警告底', 'warn', 'warn-bg', 4.5],
  ['成功字 / 成功底', 'ok', 'ok-bg', 4.5],
  ['身份色 1 / 卡片（图形）', 'accent-1', 'card', 3],
  ['身份色 1 / 身份底（图形）', 'accent-1', 'accent-bg-1', 3],
  ['身份色 3 / 卡片（图形）', 'accent-3', 'card', 3],
  ['身份色 3 / 身份底（图形）', 'accent-3', 'accent-bg-3', 3],
  ['身份色 4 / 卡片（图形）', 'accent-4', 'card', 3],
  ['身份色 4 / 身份底（图形）', 'accent-4', 'accent-bg-4', 3],
  ['身份色 5 / 卡片（图形）', 'accent-5', 'card', 3],
  ['身份色 5 / 身份底（图形）', 'accent-5', 'accent-bg-5', 3],
  ['身份色 6 / 卡片（图形）', 'accent-6', 'card', 3],
  ['身份色 6 / 身份底（图形）', 'accent-6', 'accent-bg-6', 3],
  ['身份色 7 / 卡片（图形）', 'accent-7', 'card', 3],
  ['身份色 7 / 身份底（图形）', 'accent-7', 'accent-bg-7', 3],
  ['占位符 / 卡片（装饰）', 'faint', 'card', 3],
  ['占位符 / 页面底（装饰）', 'faint', 'bg', 3],
  ['桌面图标名 / 壁纸最暗端', 'text', 'wall-lo', 4.5],
  ['桌面图标名 / 壁纸最亮端', 'text', 'wall-hi', 4.5],
  ['白字 / 长按菜单底（启动器示意）', '#FFFFFF', 'menu-bg', 4.5],
  ['红字 / 长按菜单底（卸载，示意）', 'menu-red', 'menu-bg', 4.5],
  ['图标 / 快捷方式徽章底（图形）', '#FFFFFF', 'menu-badge', 3]
];
function channel(v) {
  var c = v / 255;
  return c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
}
function lum(hex) {
  var n = parseInt(hex.slice(1), 16);
  var r = (n >> 16) & 255, g = (n >> 8) & 255, b = n & 255;
  return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b);
}
function ratio(a, b) {
  var la = lum(a), lb = lum(b);
  var hi = Math.max(la, lb), lo = Math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}
var bad = 0;
Object.keys(THEMES).forEach(function (name) {
  var t = THEMES[name];
  console.log('== ' + name + ' ==');
  PAIRS.forEach(function (p) {
    var fg = p[1] === '#FFFFFF' ? '#FFFFFF' : t[p[1]];
    var bg = t[p[2]];
    var r = ratio(fg, bg);
    var pass = r >= p[3];
    if (!pass) bad++;
    console.log((pass ? 'PASS ' : 'FAIL ') + r.toFixed(2) + ' (>= ' + p[3] + ')  ' + p[0] + '  ' + fg + ' on ' + bg);
  });
});
console.log(bad ? '有 ' + bad + ' 项不达标' : '全部达标');
process.exit(bad ? 1 : 0);
