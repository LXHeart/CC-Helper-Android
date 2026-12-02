import test from 'node:test';
import assert from 'node:assert/strict';
import { checkDesignSpec } from '../../tool/check_android_design_spec.mjs';

const goodTruth = `
## 3. 颜色令牌 · 身份色
| 令牌 | 浅色 | 深色 |
| --- | --- | --- |
| \`accent-6\` | \`#823553\` | \`#C85F88\` |
| \`accent-bg-6\` | \`#F4EBEF\` | \`#301A22\` |
| \`accent-7\` | \`#597B32\` | \`#7FBC38\` |
| \`accent-bg-7\` | \`#ECF1E3\` | \`#1D2313\` |
`;
const goodSpec = `# Design spec
| source | docs/android/design/android-design-tokens.md |

### 1.5 Identity tokens
See docs/android/design/android-design-tokens.md §3: \`--accent-6\`, \`--accent-bg-6\`, \`--accent-7\`, \`--accent-bg-7\`.

## 变更记录
| history | #823553 |
`;

test('Android 令牌只有引用、历史色值保留', () => {
  assert.deepEqual(checkDesignSpec(goodSpec, goodTruth), []);
});

test('正文规范性色值、旧唯一权威与自称取值依据都会失败', () => {
  const spec = goodSpec.replace(
    'See docs/android/design/android-design-tokens.md §3:',
    'See docs/android/design/android-design-tokens.md §3 #823553; prototypes/design-tokens.md 唯一令牌真源，以该节为准:',
  );
  const findings = checkDesignSpec(spec, goodTruth);
  assert.ok(findings.some((f) => f.rule === 'R1'));
  assert.ok(findings.some((f) => f.rule === 'R3'));
});

test('缺少 §1.5 引用或真源缺身份色行都会失败', () => {
  const noSection = goodSpec.replace(/### 1\.5 Identity tokens[\s\S]*?\n\n## 变更记录/, '## 变更记录');
  assert.ok(checkDesignSpec(noSection, goodTruth).some((f) => f.rule === 'R4'));
  assert.ok(checkDesignSpec(goodSpec, goodTruth.replace('| `accent-bg-7` | `#ECF1E3` | `#1D2313` |', '')).some((f) => f.rule === 'R5'));
});

test('缺少历史分界标题视为结构错误', () => {
  assert.ok(checkDesignSpec(goodSpec.replace('## 变更记录', '## History'), goodTruth).some((f) => f.rule === 'R0'));
});
