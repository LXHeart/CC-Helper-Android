// ============================================================================
// cc_helper_app/tool/l1_golden/cases/kinship_terms_cases.mjs —— 亲戚关系**中文词表**的金样本
// ----------------------------------------------------------------------------
// 【快照来源】历史 i18n 词表快照 = `source/i18n/kinship-data.js`
//   的 `TERMS`（词条 id → 中文）与 `ATOMS`（原子 → 中文））。
// 【为什么要这一份】批 8 的 `kinship_data.dart`（中文词表）原先只有**键集合**
//   一致性守卫 → 「把 `K.ANC_MMM` 的中文改错」这类**值漂移**仍会绿。
//   本份 fixture 把**值**也钉死（逐值断言）。
// 【id 形态】`kinship-terms/<fn>[#<序号>]`（`<fn>` = Dart 侧的路由键：
//   `term` = 词条称谓 / `atom` = 原子名）。
// 【生成方式】**只能由脚本生成**（`export_golden.mjs --module kinship-terms`），
//   **禁止手改 fixture**。
// ============================================================================

let counter = 0;
function c(fn, kind, input, output) {
  return { id: `kinship-terms/${fn}#${counter += 1}`, fn, kind, input, output };
}

export async function kinshipTermsCases(i18n) {
  const out = [];

  // ① 词条 id → 中文称谓（75 条）。
  for (const [termId, term] of Object.entries(i18n.terms)) {
    out.push(c('term', 'normal', { termId }, { term }));
  }

  // ② 原子 → 中文（12 条；拼「关系链」用）。
  for (const [atom, name] of Object.entries(i18n.atoms)) {
    out.push(c('atom', 'normal', { atom }, { name }));
  }

  return out;
}
