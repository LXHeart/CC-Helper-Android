// ============================================================================
// cc_helper_app/tool/l1_golden/cases/kinship_cases.mjs —— `kit.js` 亲戚关系族的金样本用例
// ----------------------------------------------------------------------------
// 【权威口径】输入与期望输出**都来自原 JS 实现**（miniprogram/utils/kit.js 的
//   `kinshipResolve` / `kinshipChainOfTerm`）→ 不是手写的期望值。
// 【id 形态】`kinship/<fn>[#<序号>]`（`<fn>` = Dart 侧的函数路由键）。
//
// 【覆盖矩阵】
//   ① 全部原子单步（12）× 3 性别（男 1 / 女 0 / 不限 -1）      =   36 条
//   ② 长度 2 **全组合**（12² = 144）× 3 性别                    =  432 条
//   ③ 长度 3 **全量链**（12³ = 1728；性别按序轮转 1/0/-1）        = 1728 条
//   ③' 长度 3 **性别轮扫**（每 12 条链再补齐另两种性别）          =  432 条
//   ④ 长度 4 **抽样**（20736 条链里每 173 条取 1）× 3 性别      =  360 条
//   ⑤ 边界 / 失败：空链、非法原子、超深（5 层）、词表外（4 层祖先）、
//      非数组/非串入参                                                 ≈   20 条
//   ⑥ 反查：`kinshipChainOfTerm`（词表全部 id + 词表外 id）       =   78 条
//
// 【⚠️ 故意排除的输入（不是漏测，是 JS 的原型链怪癖）】
//   `KIN_ATOMS` 是**普通对象字面量** → `KIN_ATOMS["toString"]` 会命中
//   `Object.prototype` 上的方法（**真值**）→ JS 会把 `toString` 当成合法原子
//   并算出「妈妈」。这是 JS 的原型链 bug，不是亲属语义；Dart 侧按「必须是 12 个
//   原子之一」判定 → 报 `E_KIN_ATOM`。本金样本**不收录**这类输入（收录会把
//   JS 的 bug 固化成契约）。
// ============================================================================

import { createRequire } from 'node:module';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const utilsDir = path.resolve(__dirname, '../source/utils');

let counter = 0;
function c(fn, kind, input, output) {
  return { id: `kinship/${fn}#${counter += 1}`, fn, kind, input, output };
}

/** 12 个原子（与 `KIN_ATOMS` 的键一致；顺序固定 → 用例 id 可复现）。 */
const ATOMS = ['f', 'm', 'ob', 'lb', 'os', 'ls', 'xb', 'xs', 'h', 'w', 's', 'd'];

/** 3 种我方性别：1 男 / 0 女 / -1 不限（与 JS 的 `mySex` 同口径）。 */
const SEXES = [1, 0, -1];

/** 长度 3 的性别轮扫步长（每 N 条链再补齐另两种性别）。 */
const SEX_SWEEP_STEP = 12;

/** 长度 4 的抽样步长（20736 条链里每 N 条取 1）。 */
const LEN4_SAMPLE_STEP = 173;

export async function kinshipCases(kit) {
  const out = [];
  const resolve = kit.kinshipResolve;
  const chainOfTerm = kit.kinshipChainOfTerm;

  // ① 全部原子单步 × 3 性别
  for (const a of ATOMS) {
    for (const mySex of SEXES) {
      out.push(c('kinshipResolve', 'normal',
        { chain: [a], mySex },
        resolve([a], { mySex })));
    }
  }

  // ② 长度 2 全组合 × 3 性别
  for (const a of ATOMS) {
    for (const b of ATOMS) {
      for (const mySex of SEXES) {
        out.push(c('kinshipResolve', 'normal',
          { chain: [a, b], mySex },
          resolve([a, b], { mySex })));
      }
    }
  }

  // ③ 长度 3 全量链（性别按序轮转）
  let len3Index = 0;
  for (const a of ATOMS) {
    for (const b of ATOMS) {
      for (const d of ATOMS) {
        const mySex = SEXES[len3Index % SEXES.length];
        len3Index += 1;
        out.push(c('kinshipResolve', 'normal',
          { chain: [a, b, d], mySex },
          resolve([a, b, d], { mySex })));
      }
    }
  }

  // ③' 长度 3 性别轮扫（每 12 条链再补齐另两种性别）
  len3Index = 0;
  for (const a of ATOMS) {
    for (const b of ATOMS) {
      for (const d of ATOMS) {
        if (len3Index % SEX_SWEEP_STEP === 0) {
          for (const mySex of SEXES) {
            out.push(c('kinshipResolve', 'normal',
              { chain: [a, b, d], mySex },
              resolve([a, b, d], { mySex })));
          }
        }
        len3Index += 1;
      }
    }
  }

  // ④ 长度 4 抽样 × 3 性别
  let len4Index = 0;
  for (const a of ATOMS) {
    for (const b of ATOMS) {
      for (const d of ATOMS) {
        for (const e of ATOMS) {
          if (len4Index % LEN4_SAMPLE_STEP === 0) {
            for (const mySex of SEXES) {
              out.push(c('kinshipResolve', 'normal',
                { chain: [a, b, d, e], mySex },
                resolve([a, b, d, e], { mySex })));
            }
          }
          len4Index += 1;
        }
      }
    }
  }

  // ⑤ 边界 / 失败用例
  // 空链（JS 语义 = 自己）。
  for (const mySex of SEXES) {
    out.push(c('kinshipResolve', 'boundary',
      { chain: [], mySex },
      resolve([], { mySex })));
  }
  // 非法原子（词表 / 原子表都没有）。
  for (const bad of ['zz', 'x', '爸爸', 'F', '']) {
    out.push(c('kinshipResolve', 'failure',
      { chain: [bad], mySex: 1 },
      resolve([bad], { mySex: 1 })));
  }
  // 非法原子混在链中间。
  out.push(c('kinshipResolve', 'failure',
    { chain: ['f', 'zz'], mySex: 1 },
    resolve(['f', 'zz'], { mySex: 1 })));
  // 超深（5 层 > 最大 4 层）。
  out.push(c('kinshipResolve', 'failure',
    { chain: ['f', 'f', 'f', 'f', 'f'], mySex: 1 },
    resolve(['f', 'f', 'f', 'f', 'f'], { mySex: 1 })));
  // 词表外：4 层祖先算得出 id（K.ANC_FFFF），但**词表里没有这一条**。
  out.push(c('kinshipResolve', 'failure',
    { chain: ['f', 'f', 'f', 'f'], mySex: 1 },
    resolve(['f', 'f', 'f', 'f'], { mySex: 1 })));
  // 词表外：4 层母系祖先（K.ANC_MMMM）。
  out.push(c('kinshipResolve', 'failure',
    { chain: ['m', 'm', 'm', 'm'], mySex: 1 },
    resolve(['m', 'm', 'm', 'm'], { mySex: 1 })));
  // 链格式不对：入参既不是数组也不是串。
  out.push(c('kinshipResolve', 'failure',
    { chain: 42, mySex: 1 },
    resolve(42, { mySex: 1 })));
  // 串入参（逗号分隔；空段被过滤）。
  out.push(c('kinshipResolve', 'boundary',
    { chain: 'f,ob', mySex: 1 },
    resolve('f,ob', { mySex: 1 })));
  out.push(c('kinshipResolve', 'boundary',
    { chain: ' f , ob ', mySex: 1 },
    resolve(' f , ob ', { mySex: 1 })));
  out.push(c('kinshipResolve', 'boundary',
    { chain: '', mySex: 1 },
    resolve('', { mySex: 1 })));

  // ⑥ 反查：词表全部 id + 词表外 id
  const roleChains = kit.KIN_ROLE_CHAINS;
  for (const termId of Object.keys(roleChains)) {
    out.push(c('kinshipChainOfTerm', 'normal',
      { termId },
      chainOfTerm(termId)));
  }
  for (const termId of ['K.NOT_EXIST', 'k.self', '']) {
    out.push(c('kinshipChainOfTerm', 'failure',
      { termId },
      chainOfTerm(termId)));
  }

  return out;
}
