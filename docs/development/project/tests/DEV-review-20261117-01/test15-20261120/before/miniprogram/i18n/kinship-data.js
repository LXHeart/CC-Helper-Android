/**
 * 亲戚关系计算器 · **词表与文案数据**（r47 新增）
 * ============================================================================
 * ⚠️ **为什么单独一个文件**：
 *   - 本目录（`miniprogram/i18n/`）是 A5「零中文字面量」断言的**豁免目录**
 *     （只有 i18n 字典本体与 `utils/core.js` 豁免）→ 亲属称谓的中文词表
 *     **只能**放这儿；
 *   - 词表有 60+ 条，塞进 `index.js` 会把那个共享文件撑大、且每次改动都要
 *     跟并发工作区做 hunk 级暂存 → 独立成文件 = 零冲突面。
 *
 * ⚠️ **L1 层（`utils/kit.js`）里一个字的中文都没有**：
 *   L1 只认**词条 id**（`K.FATHER` 这种），中文全部由本文件提供。
 *
 * ⚠️ **词表口径（r47 定稿）**：**通称优先**，不采用「排行优先」的方言写法。
 *   例：母亲的哥哥 → 本表给「舅舅」；某些工具给「大舅」（排行式）。
 *   理由：用户问的是「我该叫他什么」，通称才是他张嘴要用的那个词。
 *   （口径分歧逐条登记在 `docs/requirements/kit/research.md` R-19。）
 *
 * ⚠️ **数据来源与授权**：
 *   词条集合参考了两份**独立**的 MIT 实现（`web-chao/relationship`、
 *   `cunyu1943/ToolBox`）交叉核对；**中文写法取通称**，
 *   不是任一方的逐字复制。详见底账 R-19。
 */
"use strict";

/**
 * 词条 id → 中文称谓。
 * ⚠️ **id 与 L1 的 `KIN_ROLE_CHAINS` 一一对应** —— 少一条 → 那一项渲染成空白；
 *   多一条 → L1 根本不会返回它（死数据）。两端都有守卫钉死。
 */
var TERMS = {
  // —— 自己 / 父母 ——
  "K.SELF": "自己",
  "K.FATHER": "爸爸",
  "K.MOTHER": "妈妈",
  // —— 祖辈（**「外」标记挂在母系环节上**：f→m 的那一环是母系 → 挂一个「外」）——
  "K.ANC_FF": "爷爷",
  "K.ANC_FM": "奶奶",
  "K.ANC_MF": "外公",
  "K.ANC_MM": "外婆",
  "K.ANC_FFF": "曾祖父",
  "K.ANC_FFM": "曾祖母",
  "K.ANC_FMF": "曾外祖父",
  "K.ANC_FMM": "曾外祖母",
  "K.ANC_MFF": "外曾祖父",
  "K.ANC_MFM": "外曾祖母",
  "K.ANC_MMF": "外曾外祖父",
  "K.ANC_MMM": "外曾外祖母",
  // —— 旁系长辈 ——
  "K.PAT_UNCLE_E": "伯父",
  "K.PAT_UNCLE_Y": "叔叔",
  "K.PAT_AUNT": "姑姑",
  "K.JIU_UNCLE": "舅舅",
  "K.YI_AUNT": "姨妈",
  "K.PAT_UNCLE_W_E": "伯母",
  "K.PAT_UNCLE_W_Y": "婶婶",
  "K.GU_AUNT_H": "姑父",
  "K.JIU_UNCLE_W": "舅妈",
  "K.YI_AUNT_H": "姨父",
  // —— 平辈 ——
  "K.SIB_M_E": "哥哥",
  "K.SIB_M_Y": "弟弟",
  "K.SIB_F_E": "姐姐",
  "K.SIB_F_Y": "妹妹",
  "K.C_PAT_M_E": "堂哥",
  "K.C_PAT_M_Y": "堂弟",
  "K.C_PAT_F_E": "堂姐",
  "K.C_PAT_F_Y": "堂妹",
  "K.C_GU_M_E": "姑表哥",
  "K.C_GU_M_Y": "姑表弟",
  "K.C_GU_F_E": "姑表姐",
  "K.C_GU_F_Y": "姑表妹",
  "K.C_JIU_M_E": "舅表哥",
  "K.C_JIU_M_Y": "舅表弟",
  "K.C_JIU_F_E": "舅表姐",
  "K.C_JIU_F_Y": "舅表妹",
  "K.C_YI_M_E": "姨表哥",
  "K.C_YI_M_Y": "姨表弟",
  "K.C_YI_F_E": "姨表姐",
  "K.C_YI_F_Y": "姨表妹",
  // —— 晚辈 ——
  "K.SON": "儿子",
  "K.DAUGHTER": "女儿",
  "K.NEPHEW": "侄子",
  "K.NIECE": "侄女",
  "K.MAT_NEPHEW": "外甥",
  "K.MAT_NIECE": "外甥女",
  "K.GRANDSON": "孙子",
  "K.GRANDDAUGHTER": "孙女",
  "K.MAT_GRANDSON": "外孙",
  "K.MAT_GRANDDAUGHTER": "外孙女",
  // —— 姻亲 ——
  "K.HUSBAND": "老公",
  "K.WIFE": "老婆",
  "K.FATHER_IN_LAW": "公公",
  "K.MOTHER_IN_LAW": "婆婆",
  "K.FATHER_IN_LAW_W": "岳父",
  "K.MOTHER_IN_LAW_W": "岳母",
  "K.SIB_M_W_E": "嫂子",
  "K.SIB_M_W_Y": "弟媳",
  "K.SIB_F_H_E": "姐夫",
  "K.SIB_F_H_Y": "妹夫",
  "K.DAUGHTER_IN_LAW": "儿媳",
  "K.SON_IN_LAW": "女婿",
  // —— 反向用词（对方叫我：小叔子 / 大伯子 / 小舅子 / 大舅子 …）——
  "K.IW_SIB_M_E": "小叔子",
  "K.IW_SIB_M_Y": "大伯子",
  "K.IW_SIB_F_E": "小舅子",
  "K.IW_SIB_F_Y": "大舅子",
  "K.IW_SIB_M_E_F": "小姑子",
  "K.IW_SIB_M_Y_F": "大姑子",
  "K.IW_SIB_F_E_F": "小姨子",
  "K.IW_SIB_F_Y_F": "大姨子"
};

/**
 * 常见别名 → 词条 id（供「输入称呼反查」用）。
 * ⚠️ **别名不得与 `TERMS` 的正式词条重复**（重复 → 反查会命中两个 id → 结果打架）。
 * ⚠️ **r47 实测修掉的坑**：这条纪律**原先只有注释、没有守卫**（守卫写成了「拿别名键去查
 *   `TERMS`（它以**词条 id** 为键）→ 恒真 → 谁也抓不到」）→ 表里**真的躺着 4 条重复**：
 *   「孙子」「孙女」「外孙」「外孙女」（都是正式词条的中文，别名表里又抄了一份）。
 *   → 这 4 条**已删**（反查本来就能命中正式词条 → 删掉不损失任何功能，只是**去掉一处真相**）；
 *   → 并把守卫改成**同口径**：拿别名键去比 `TERMS` 的**中文**（`Object.values(TERMS)`）。
 */
var ALIASES = {
  "父亲": "K.FATHER", "母亲": "K.MOTHER",
  "祖父": "K.ANC_FF", "祖母": "K.ANC_FM",
  "姥爷": "K.ANC_MF", "姥娘": "K.ANC_MM", "姥姥": "K.ANC_MM",
  "伯伯": "K.PAT_UNCLE_E", "伯": "K.PAT_UNCLE_E",
  "姑妈": "K.PAT_AUNT", "姑母": "K.PAT_AUNT",
  "舅父": "K.JIU_UNCLE", "舅": "K.JIU_UNCLE",
  "姨母": "K.YI_AUNT", "小姨": "K.YI_AUNT",
  "姑丈": "K.GU_AUNT_H", "姨丈": "K.YI_AUNT_H",
  "丈夫": "K.HUSBAND", "妻子": "K.WIFE",
  "侄": "K.NEPHEW", "甥": "K.MAT_NEPHEW",
  "堂兄弟": "K.C_PAT_M_E", "堂姐妹": "K.C_PAT_F_E",
  "表兄弟": "K.C_GU_M_E", "表姐妹": "K.C_GU_F_E"
};

/**
 * 原子 → 中文（拼「关系链」用：爸爸的哥哥 …）。
 * ⚠️ **键必须与 L1 的 `KIN_ATOMS` 一致**（守卫钉死）。
 */
var ATOMS = {
  f: "爸爸", m: "妈妈",
  ob: "哥哥", lb: "弟弟", os: "姐姐", ls: "妹妹",
  xb: "兄弟", xs: "姐妹",
  h: "老公", w: "老婆",
  s: "儿子", d: "女儿"
};

/**
 * 页面文案（A5：用户可见文案全走 i18n）。
 */
var UI = {
  title: "亲戚关系",
  hint: "一层层往上叠，看清楚怎么称呼",
  buildTitle: "先选关系",
  chainTitle: "现在叠到",
  chainEmpty: "还没选关系",
  resultTitle: "结果",
  callTitle: "我该叫他",
  callTitleF: "我该叫她",
  reverseTitle: "他该叫我",
  reverseTitleF: "她该叫我",
  chainLabel: "关系链",
  join: "的",
  sexTitle: "我是",
  sexAny: "不限",
  sexMale: "男",
  sexFemale: "女",
  undo: "撤销",
  reset: "清空",
  searchTitle: "按称呼反查",
  searchPlaceholder: "输入称呼，如：伯父",
  searchBtn: "查",
  searchEmpty: "没这个词",
  searchHit: "这个词是",
  multiHint: "可能是其中一种",
  noteAssumption: "按「同一父母的兄弟姐妹共享父母」的常见家庭情况归并",
  errEmpty: "先选一个关系再算",
  errUnsupported: "这种关系算不了",
  errDepth: "层数太深了",
  errAtom: "关系里有不认识的部分",
  errChain: "关系格式不对",
  /** L1 错误码 → 文案（**错误码是唯一真相源**，中文只在这里）。 */
  err: {
    E_KIN_CHAIN: "关系格式不对",
    E_KIN_ATOM: "关系里有不认识的部分",
    E_KIN_DEPTH: "层数太深了",
    E_KIN_UNSUPPORTED: "这种关系算不了"
  },
  reverseNone: "这一层暂时不支持反查",
  stepHint: "点一下就叠一层"
};

module.exports = {
  terms: TERMS,
  aliases: ALIASES,
  atoms: ATOMS,
  ui: UI
};
