// ============================================================================
// lib/core_logic/kit/kinship_data.dart —— 亲戚关系族的**词表与文案数据**
// ----------------------------------------------------------------------------
// 【对应】cc_helper_app/tool/l1_golden/source/i18n/kinship-data.js（小程序 i18n 词表，本批移植）。
//
// 【为什么中文只在这里】
//   `kinship.dart` 是 L1 层：**零中文字面量**（只认原子 id 与词条 id）；
//   亲属称谓的中文词表**只能**放本文件（对应小程序的「i18n 目录豁免」纪律）。
//
// 【口径（照搬 r47 定稿）】
//   · **通称优先**，不采用「排行优先」的方言写法（母亲的哥哥 → 「舅舅」，
//     不是「大舅」）→ 用户问的是「我该叫他什么」，通称才是张嘴要用的那个词；
//   · **词表 id 与 L1 的 `kinRoleChains` 一一对应** —— 少一条 → 那一项渲染
//     成空白；多一条 → L1 根本不会返回它（死数据）。两端都有守卫钉死
//     （见 `test/core_logic/kinship_data_test.dart`）。
// ============================================================================

/// 词条 id → 中文称谓（**与 L1 的 `kinRoleChains` 同键集**）。
const Map<String, String> kinTerms = <String, String>{
  // —— 自己 / 父母 ——
  'K.SELF': '自己',
  'K.FATHER': '爸爸',
  'K.MOTHER': '妈妈',
  // —— 祖辈（**「外」标记挂在母系环节上**：f→m 的那一环是母系 → 挂一个「外」）——
  'K.ANC_FF': '爷爷',
  'K.ANC_FM': '奶奶',
  'K.ANC_MF': '外公',
  'K.ANC_MM': '外婆',
  'K.ANC_FFF': '曾祖父',
  'K.ANC_FFM': '曾祖母',
  'K.ANC_FMF': '曾外祖父',
  'K.ANC_FMM': '曾外祖母',
  'K.ANC_MFF': '外曾祖父',
  'K.ANC_MFM': '外曾祖母',
  'K.ANC_MMF': '外曾外祖父',
  'K.ANC_MMM': '外曾外祖母',
  // —— 旁系长辈 ——
  'K.PAT_UNCLE_E': '伯父',
  'K.PAT_UNCLE_Y': '叔叔',
  'K.PAT_AUNT': '姑姑',
  'K.JIU_UNCLE': '舅舅',
  'K.YI_AUNT': '姨妈',
  'K.PAT_UNCLE_W_E': '伯母',
  'K.PAT_UNCLE_W_Y': '婶婶',
  'K.GU_AUNT_H': '姑父',
  'K.JIU_UNCLE_W': '舅妈',
  'K.YI_AUNT_H': '姨父',
  // —— 平辈 ——
  'K.SIB_M_E': '哥哥',
  'K.SIB_M_Y': '弟弟',
  'K.SIB_F_E': '姐姐',
  'K.SIB_F_Y': '妹妹',
  'K.C_PAT_M_E': '堂哥',
  'K.C_PAT_M_Y': '堂弟',
  'K.C_PAT_F_E': '堂姐',
  'K.C_PAT_F_Y': '堂妹',
  'K.C_GU_M_E': '姑表哥',
  'K.C_GU_M_Y': '姑表弟',
  'K.C_GU_F_E': '姑表姐',
  'K.C_GU_F_Y': '姑表妹',
  'K.C_JIU_M_E': '舅表哥',
  'K.C_JIU_M_Y': '舅表弟',
  'K.C_JIU_F_E': '舅表姐',
  'K.C_JIU_F_Y': '舅表妹',
  'K.C_YI_M_E': '姨表哥',
  'K.C_YI_M_Y': '姨表弟',
  'K.C_YI_F_E': '姨表姐',
  'K.C_YI_F_Y': '姨表妹',
  // —— 晚辈 ——
  'K.SON': '儿子',
  'K.DAUGHTER': '女儿',
  'K.NEPHEW': '侄子',
  'K.NIECE': '侄女',
  'K.MAT_NEPHEW': '外甥',
  'K.MAT_NIECE': '外甥女',
  'K.GRANDSON': '孙子',
  'K.GRANDDAUGHTER': '孙女',
  'K.MAT_GRANDSON': '外孙',
  'K.MAT_GRANDDAUGHTER': '外孙女',
  // —— 姻亲 ——
  'K.HUSBAND': '老公',
  'K.WIFE': '老婆',
  'K.FATHER_IN_LAW': '公公',
  'K.MOTHER_IN_LAW': '婆婆',
  'K.FATHER_IN_LAW_W': '岳父',
  'K.MOTHER_IN_LAW_W': '岳母',
  'K.SIB_M_W_E': '嫂子',
  'K.SIB_M_W_Y': '弟媳',
  'K.SIB_F_H_E': '姐夫',
  'K.SIB_F_H_Y': '妹夫',
  'K.DAUGHTER_IN_LAW': '儿媳',
  'K.SON_IN_LAW': '女婿',
  // —— 反向用词（对方叫我：小叔子 / 大伯子 / 小舅子 / 大舅子 …）——
  'K.IW_SIB_M_E': '小叔子',
  'K.IW_SIB_M_Y': '大伯子',
  'K.IW_SIB_F_E': '小舅子',
  'K.IW_SIB_F_Y': '大舅子',
  'K.IW_SIB_M_E_F': '小姑子',
  'K.IW_SIB_M_Y_F': '大姑子',
  'K.IW_SIB_F_E_F': '小姨子',
  'K.IW_SIB_F_Y_F': '大姨子',
};

/// 原子 → 中文（拼「关系链」用：爸爸的哥哥 …）。
///
/// ⚠️ **键必须与 L1 的 `kinAtoms` 一致**（守卫钉死）。
const Map<String, String> kinAtomNames = <String, String>{
  'f': '爸爸',
  'm': '妈妈',
  'ob': '哥哥',
  'lb': '弟弟',
  'os': '姐姐',
  'ls': '妹妹',
  'xb': '兄弟',
  'xs': '姐妹',
  'h': '老公',
  'w': '老婆',
  's': '儿子',
  'd': '女儿',
};

/// 中文步进词 → 原子 id（**对话入参的唯一映射处**）。
///
/// ⚠️ **映射只此一处**：工具入参先过这张表 → 再交给 L1 的 `kinResolve`
///   （L1 只认原子 id，**不认中文**）。
/// ⚠️ **一个词只对应一个原子**（没有歧义）；**同一个原子可以有多个词**
///   （`丈夫` / `老公` → `h`，`妻子` / `老婆` → `w`）。
/// ⚠️ 「老公 / 老婆」既是**输入用词**，也是 `kinAtomNames` 里的**关系链
///   展示名**（沿用小程序 i18n 的 ATOMS 写法）——展示名与输入用词**同源但
///   不同表**（`kinAtomNames` 只有 12 个原子的展示名）。
const Map<String, String> kinChainAliases = <String, String>{
  '爸爸': 'f',
  '妈妈': 'm',
  '哥哥': 'ob',
  '弟弟': 'lb',
  '姐姐': 'os',
  '妹妹': 'ls',
  '兄弟': 'xb',
  '姐妹': 'xs',
  '丈夫': 'h',
  '妻子': 'w',
  '老公': 'h',
  '老婆': 'w',
  '儿子': 's',
  '女儿': 'd',
};

/// 常见**称呼别名** → 词条 id（供「按称呼反查」用；逐条照搬
/// `cc_helper_app/tool/l1_golden/source/i18n/kinship-data.js` 的 `ALIASES`，见 C04-1）。
///
/// ⚠️ **别名不得与 `kinTerms` 的正式中文称谓撞名**（撞了 → 反查会命中两个
///   id → 结果打架）。历史守卫按同一口径把别名键与 `Object.values(TERMS)` 对比；
///   Dart 侧同口径守卫见
///   `test/core_logic/kinship_aliases_test.dart`。
/// ⚠️ **别名是「称呼」，不是「步进词」**：命中后经 `kinChainOfTerm(词条 id)`
///   展开成**原子链**再交给 `kinResolve`（与「爸爸」「哥哥」这类步进词走的是
///   两条不同的映射，见 `kinChainAliases`）。
/// ⚠️ 词条 id **必须在 `kinRoleChains` 里**（否则展开不出链 → 死数据）。
/// ⚠️ **条数口径**：本表 **25 个键**。批 10 发现单写「24 条」是数法差异
///   （「姥娘」与「姥姥」两个键同指 `K.ANC_MM`：只数不重复目标 id 得 24）。
///   以 `cc_helper_app/tool/l1_golden/source/i18n/kinship-data.js` 的键为准（25）；内容与该文件**全等**
///   （守卫 `test/core_logic/kinship_aliases_test.dart` 钉住全等 + 条数）。
const Map<String, String> kinTermAliases = <String, String>{
  '父亲': 'K.FATHER',
  '母亲': 'K.MOTHER',
  '祖父': 'K.ANC_FF',
  '祖母': 'K.ANC_FM',
  '姥爷': 'K.ANC_MF',
  '姥娘': 'K.ANC_MM',
  '姥姥': 'K.ANC_MM',
  '伯伯': 'K.PAT_UNCLE_E',
  '伯': 'K.PAT_UNCLE_E',
  '姑妈': 'K.PAT_AUNT',
  '姑母': 'K.PAT_AUNT',
  '舅父': 'K.JIU_UNCLE',
  '舅': 'K.JIU_UNCLE',
  '姨母': 'K.YI_AUNT',
  '小姨': 'K.YI_AUNT',
  '姑丈': 'K.GU_AUNT_H',
  '姨丈': 'K.YI_AUNT_H',
  '丈夫': 'K.HUSBAND',
  '妻子': 'K.WIFE',
  '侄': 'K.NEPHEW',
  '甥': 'K.MAT_NEPHEW',
  '堂兄弟': 'K.C_PAT_M_E',
  '堂姐妹': 'K.C_PAT_F_E',
  '表兄弟': 'K.C_GU_M_E',
  '表姐妹': 'K.C_GU_F_E',
};

/// 错误码 → 中文文案（**错误码是唯一真相源**）。
const Map<String, String> kinErrText = <String, String>{
  'E_KIN_CHAIN': '关系格式不对。',
  'E_KIN_ATOM': '关系里有不认识的部分。',
  'E_KIN_DEPTH': '层数太深了（最多 4 层）。',
  'E_KIN_UNSUPPORTED': '这种关系算不了。',
};

/// 家族假设说明（**写进界面文案，不藏着**）。
const String kinNoteAssumption =
    '按「同一父母的兄弟姐妹共享父母」的常见家庭情况归并，继亲 / 重组家庭不在本工具的假设内。';

/// 词表覆盖说明（**写进界面文案**）。
const String kinNoteScope =
    '按通称口径（母亲的哥哥叫「舅舅」，不叫「大舅」）；词表到曾祖辈为止，'
    '再往上或算不出的关系会如实说算不了，不猜。';
