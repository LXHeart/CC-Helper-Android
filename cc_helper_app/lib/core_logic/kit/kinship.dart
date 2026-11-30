// ============================================================================
// lib/core_logic/kit/kinship.dart —— L1 `utils/kit.js` 亲戚关系族移植
// ----------------------------------------------------------------------------
// 【权威】原 JS 实现（cc_helper_app/tool/l1_golden/source/utils/kit.js :2956-3427）是权威；
//   本文件**逐语义移植**，**不一致即移植缺陷**（不是改 fixture 凑绿）。
// 【口径】照搬原实现：
//   ① **零中文**：L1 只认**原子 id**（`f` / `m` / `ob` …）与**词条 id**
//      （`K.FATHER` …）；中文全部在 `kinship_data.dart`（对应小程序的
//      `i18n/kinship-data.js`）。
//   ② **生成式结构**（不是「链 → 词」的平铺表）：先算辈分差 / 血缘线 /
//      结构角色，再按角色查词条 → 「外」标记**挂在每一个母系环节上**。
//   ③ **通称优先**（母亲的哥哥 → 「舅舅」，不是「大舅」）。
//   ④ **算得出 id ≠ 算得出称呼**：词表（`kinRoleChains`）只到**曾祖辈**
//      （3 层），而最大层数是 4 → 4 层祖先**如实报不支持**，不给空白。
//   ⑤ **链必须被完整消费**：各分支只认固定段数 → 更长的链**不许只答前缀**
//      （那等于给了一个不对应的称呼 = 界面说谎）。
//   ⑥ **家族假设**：同一父母的兄弟姐妹**共享父母**（继亲 / 重组家庭不在假设内）。
// ============================================================================

/// 原子表项（性别 / 辈分差 / 长幼 / 是否配偶）。
class KinAtom {
  /// 构造原子表项。
  const KinAtom({
    required this.sex,
    required this.gen,
    required this.ord,
    this.spouse = false,
  });

  /// 目标性别（1 男 / 0 女）。
  final int sex;

  /// 辈分差（正 = 长辈 / 0 = 平辈 / 负 = 晚辈）。
  final int gen;

  /// 长幼（`e` 年长 / `y` 年幼 / null 未知）。
  final String? ord;

  /// 是否配偶原子。
  final bool spouse;
}

/// 原子表（12 个）。
const Map<String, KinAtom> kinAtoms = <String, KinAtom>{
  'f': KinAtom(sex: 1, gen: 1, ord: null),
  'm': KinAtom(sex: 0, gen: 1, ord: null),
  's': KinAtom(sex: 1, gen: -1, ord: null),
  'd': KinAtom(sex: 0, gen: -1, ord: null),
  'h': KinAtom(sex: 1, gen: 0, ord: null, spouse: true),
  'w': KinAtom(sex: 0, gen: 0, ord: null, spouse: true),
  'ob': KinAtom(sex: 1, gen: 0, ord: 'e'),
  'lb': KinAtom(sex: 1, gen: 0, ord: 'y'),
  'os': KinAtom(sex: 0, gen: 0, ord: 'e'),
  'ls': KinAtom(sex: 0, gen: 0, ord: 'y'),
  'xb': KinAtom(sex: 1, gen: 0, ord: null),
  'xs': KinAtom(sex: 0, gen: 0, ord: null),
};

/// 兄弟姐妹原子集。
const Set<String> kinSibAtoms = <String>{'ob', 'lb', 'os', 'ls', 'xb', 'xs'};

/// 长辈原子集（父母）。
const Set<String> kinUpAtoms = <String>{'f', 'm'};

/// 晚辈原子集（子女）。
const Set<String> kinDownAtoms = <String>{'s', 'd'};

/// 配偶原子集。
const Set<String> kinSpouseAtoms = <String>{'h', 'w'};

/// 词条 id → 规范关系链（**词表的真相源**；中文称谓在 `kinship_data.dart`）。
///
/// ⚠️ **「自己」（`K.SELF`）的规范链是空串** → 判「词表里没有」时必须判
///   **键不存在**，不能用「值为假」，否则会把自己误判成算不了。
const Map<String, String> kinRoleChains = <String, String>{
  'K.SELF': '',
  'K.FATHER': 'f',
  'K.MOTHER': 'm',
  'K.ANC_FF': 'f,f',
  'K.ANC_FM': 'f,m',
  'K.ANC_MF': 'm,f',
  'K.ANC_MM': 'm,m',
  'K.ANC_FFF': 'f,f,f',
  'K.ANC_FFM': 'f,f,m',
  'K.ANC_FMF': 'f,m,f',
  'K.ANC_FMM': 'f,m,m',
  'K.ANC_MFF': 'm,f,f',
  'K.ANC_MFM': 'm,f,m',
  'K.ANC_MMF': 'm,m,f',
  'K.ANC_MMM': 'm,m,m',
  'K.PAT_UNCLE_E': 'f,ob',
  'K.PAT_UNCLE_Y': 'f,lb',
  'K.PAT_AUNT': 'f,xs',
  'K.JIU_UNCLE': 'm,xb',
  'K.YI_AUNT': 'm,xs',
  'K.PAT_UNCLE_W_E': 'f,ob,w',
  'K.PAT_UNCLE_W_Y': 'f,lb,w',
  'K.GU_AUNT_H': 'f,os,h',
  'K.JIU_UNCLE_W': 'm,xb,w',
  'K.YI_AUNT_H': 'm,xs,h',
  'K.SIB_M_E': 'ob',
  'K.SIB_M_Y': 'lb',
  'K.SIB_F_E': 'os',
  'K.SIB_F_Y': 'ls',
  'K.C_PAT_M_E': 'f,xb,s',
  'K.C_PAT_M_Y': 'f,xb,s',
  'K.C_PAT_F_E': 'f,xb,d',
  'K.C_PAT_F_Y': 'f,xb,d',
  'K.C_GU_M_E': 'f,xs,s',
  'K.C_GU_M_Y': 'f,xs,s',
  'K.C_GU_F_E': 'f,xs,d',
  'K.C_GU_F_Y': 'f,xs,d',
  'K.C_JIU_M_E': 'm,xb,s',
  'K.C_JIU_M_Y': 'm,xb,s',
  'K.C_JIU_F_E': 'm,xb,d',
  'K.C_JIU_F_Y': 'm,xb,d',
  'K.C_YI_M_E': 'm,xs,s',
  'K.C_YI_M_Y': 'm,xs,s',
  'K.C_YI_F_E': 'm,xs,d',
  'K.C_YI_F_Y': 'm,xs,d',
  'K.SON': 's',
  'K.DAUGHTER': 'd',
  'K.NEPHEW': 'xb,s',
  'K.NIECE': 'xb,d',
  'K.MAT_NEPHEW': 'xs,s',
  'K.MAT_NIECE': 'xs,d',
  'K.GRANDSON': 's,s',
  'K.GRANDDAUGHTER': 's,d',
  'K.MAT_GRANDSON': 'd,s',
  'K.MAT_GRANDDAUGHTER': 'd,d',
  'K.HUSBAND': 'h',
  'K.WIFE': 'w',
  'K.FATHER_IN_LAW': 'h,f',
  'K.MOTHER_IN_LAW': 'h,m',
  'K.FATHER_IN_LAW_W': 'w,f',
  'K.MOTHER_IN_LAW_W': 'w,m',
  'K.SIB_M_W_E': 'xb,w',
  'K.SIB_M_W_Y': 'xb,w',
  'K.SIB_F_H_E': 'xs,h',
  'K.SIB_F_H_Y': 'xs,h',
  'K.DAUGHTER_IN_LAW': 's,w',
  'K.SON_IN_LAW': 'd,h',
  'K.IW_SIB_M_E': 'xb,w',
  'K.IW_SIB_M_Y': 'lb,w',
  'K.IW_SIB_F_E': 'xs,h',
  'K.IW_SIB_F_Y': 'ls,h',
  'K.IW_SIB_M_E_F': 'xb,w',
  'K.IW_SIB_M_Y_F': 'lb,w',
  'K.IW_SIB_F_E_F': 'xs,h',
  'K.IW_SIB_F_Y_F': 'ls,h',
};

/// 错误码（本层唯一真相源；中文在 `kinship_data.dart`）。
///
/// · `kinErrChain` = 关系格式不对；
/// · `kinErrAtom` = 关系里有不认识的部分；
/// · `kinErrDepth` = 层数太深（超过 [kinMaxDepth]）；
/// · `kinErrUnsupported` = 这种关系算不了（含**词表里没有这个称呼**）。
const String kinErrChain = 'E_KIN_CHAIN';

/// 错误码：关系里有不认识的部分。
const String kinErrAtom = 'E_KIN_ATOM';

/// 错误码：层数太深（超过 [kinMaxDepth]）。
const String kinErrDepth = 'E_KIN_DEPTH';

/// 错误码：这种关系算不了（含词表里没有这个称呼）。
const String kinErrUnsupported = 'E_KIN_UNSUPPORTED';

/// 关系链的最大层数（超过就算不了，如实报错）。
const int kinMaxDepth = 4;

/// 我方性别（1 男 / 0 女 / **-1 未知**）。
const int kinSexUnknown = -1;

/// 关系描述（`describe` 的结果）。
class KinDesc {
  /// 构造关系描述。
  const KinDesc({
    required this.gen,
    required this.line,
    required this.sub,
    required this.sex,
    required this.ord,
    this.ups,
    this.base,
    this.baseOrd,
    this.baseSex,
  });

  /// 辈分差（正 = 长辈 / 0 = 平辈 / 负 = 晚辈）。
  final int gen;

  /// 血缘线（`pat` 父系 / `gu` 姑系 / `jiu` 舅系 / `yi` 姨系 /
  /// `self` 同辈本支 / `mat` 母系直系 / `selfm` 母系隔代）。
  final String line;

  /// 结构角色（`self` / `direct` / `anc` / `collateral` / `collateral_w` /
  /// `collateral_h` / `cousin` / `sib` / `sib_amb` / `sib_w` / `nephew` /
  /// `nephew_m` / `child` / `grandchild` / `spouse` / `inlaw_parent` /
  /// `child_inlaw` / `inlaw_sib`）。
  final String sub;

  /// 目标性别（1 男 / 0 女 / **-1 未知**）。
  final int sex;

  /// 长幼（`e` 年长 / `y` 年幼 / null 未知）。
  final String? ord;

  /// 直系祖先的 up 序列（如 `f,f,m`）。
  final List<String>? ups;

  /// 基础原子（`pat` / `gu` / `jiu` / `yi` / `s` / `d` / `h` / `w`）。
  final String? base;

  /// 中间那代的长幼（反向称呼定「伯父 / 叔叔」用）。
  final String? baseOrd;

  /// 中间那代的性别（`sib_w` / `inlaw_sib` 用）。
  final int? baseSex;
}

/// 直系祖先词条 id（up 序列 → `K.ANC_XXX`）。
///
/// ⚠️ **「外」标记挂在每一个母系环节上**（第一个 up 是 m → 前置「外」；
///   第二个 up 是 m → 「曾」后再缀一个「外」）。
/// ⚠️ 词条 id **只编码 up 序列**（末位字母已含目标性别）→ 不另加性别后缀。
String kinAncTermId(List<String> ups) => 'K.ANC_${ups.join().toUpperCase()}';

/// 旁系长辈（父 / 母的兄弟姐妹）→ 词条 id 列表。
List<String> kinCollateralTermIds(String line, int sex, String? ord) {
  if (line == 'pat') {
    if (sex == 1) {
      if (ord == 'e') return const <String>['K.PAT_UNCLE_E'];
      if (ord == 'y') return const <String>['K.PAT_UNCLE_Y'];
      return const <String>['K.PAT_UNCLE_E', 'K.PAT_UNCLE_Y'];
    }
    return const <String>['K.PAT_AUNT'];
  }
  if (line == 'gu') return const <String>['K.PAT_AUNT'];
  if (line == 'jiu') return const <String>['K.JIU_UNCLE'];
  if (line == 'yi') return const <String>['K.YI_AUNT'];
  return const <String>[];
}

/// 表兄弟姐妹 → 词条 id 列表。
List<String> kinCousinTermIds(String line, int sex, String? ord) {
  final pre = line == 'pat'
      ? 'K.C_PAT'
      : line == 'gu'
      ? 'K.C_GU'
      : line == 'jiu'
      ? 'K.C_JIU'
      : 'K.C_YI';
  List<String> one(String s) {
    if (ord == 'e') return <String>['${pre}_${s}_E'];
    if (ord == 'y') return <String>['${pre}_${s}_Y'];
    return <String>['${pre}_${s}_E', '${pre}_${s}_Y'];
  }

  // ⚠️ sex = -1（**我方性别未知**）→ **男女两档都要列**（只列一档 = 漏解）。
  if (sex == 1) return one('M');
  if (sex == 0) return one('F');
  return <String>[...one('M'), ...one('F')];
}

/// 同辈兄弟姐妹 → 词条 id 列表。
List<String> kinSiblingTermIds(int sex, String? ord) {
  final male = ord == 'e'
      ? const <String>['K.SIB_M_E']
      : ord == 'y'
      ? const <String>['K.SIB_M_Y']
      : const <String>['K.SIB_M_E', 'K.SIB_M_Y'];
  if (sex == 1) return male;
  final female = ord == 'e'
      ? const <String>['K.SIB_F_E']
      : ord == 'y'
      ? const <String>['K.SIB_F_Y']
      : const <String>['K.SIB_F_E', 'K.SIB_F_Y'];
  if (sex == 0) return female;
  return <String>[...male, ...female];
}

/// 关系描述：链 → 结构描述（**算不出返回 null**）。
KinDesc? kinDescribe(List<String> chain) {
  if (chain.isEmpty) {
    return const KinDesc(gen: 0, line: 'self', sub: 'self', sex: -1, ord: null);
  }

  final a0 = chain[0];

  // ① 父母系
  if (kinUpAtoms.contains(a0)) {
    final a1 = chain.length > 1 ? chain[1] : null;
    if (a1 == null) {
      return KinDesc(
        gen: 1,
        line: a0 == 'f' ? 'pat' : 'mat',
        sub: 'direct',
        sex: a0 == 'f' ? 1 : 0,
        ord: null,
      );
    }
    if (kinUpAtoms.contains(a1)) {
      // 直系祖先：后面必须全是 up
      for (var i = 2; i < chain.length; i++) {
        if (!kinUpAtoms.contains(chain[i])) return null;
      }
      final ups = List<String>.from(chain);
      return KinDesc(
        gen: ups.length,
        line: ups[0] == 'f' ? 'pat' : 'mat',
        sub: 'anc',
        ups: ups,
        sex: chain[chain.length - 1] == 'f' ? 1 : 0,
        ord: null,
      );
    }
    if (kinSibAtoms.contains(a1)) {
      final sib = kinAtoms[a1]!;
      final line = a0 == 'f'
          ? (sib.sex == 1 ? 'pat' : 'gu')
          : (sib.sex == 1 ? 'jiu' : 'yi');
      final rest = chain.length > 2 ? chain.sublist(2) : const <String>[];
      if (rest.isEmpty) {
        return KinDesc(
          gen: 1,
          line: line,
          sub: 'collateral',
          sex: sib.sex,
          ord: sib.ord,
        );
      }
      final a2 = rest[0];
      if (kinSpouseAtoms.contains(a2)) {
        // 旁系长辈的配偶
        // ⚠️ **链必须被完整消费**：本分支只认 3 段（up, sibling, spouse）→
        //   链更长时**不许只答前缀** → 如实算不了。
        if (chain.length > 3) return null;
        final sp = kinAtoms[a2]!;
        if (line == 'pat' && sp.sex == 0) {
          return KinDesc(
            gen: 1,
            line: line,
            sub: 'collateral_w',
            sex: 0,
            ord: sib.ord,
            base: 'pat',
          );
        }
        if (line == 'gu' && sp.sex == 1) {
          return KinDesc(
            gen: 1,
            line: line,
            sub: 'collateral_h',
            sex: 1,
            ord: sib.ord,
            base: 'gu',
          );
        }
        if (line == 'jiu' && sp.sex == 0) {
          return KinDesc(
            gen: 1,
            line: line,
            sub: 'collateral_w',
            sex: 0,
            ord: sib.ord,
            base: 'jiu',
          );
        }
        if (line == 'yi' && sp.sex == 1) {
          return KinDesc(
            gen: 1,
            line: line,
            sub: 'collateral_h',
            sex: 1,
            ord: sib.ord,
            base: 'yi',
          );
        }
        return null;
      }
      if (kinDownAtoms.contains(a2)) {
        // 表兄弟姐妹
        // ⚠️ **链必须被完整消费**：本分支只认 3 段（up, sibling, down）。
        if (chain.length > 3) return null;
        return KinDesc(
          gen: 0,
          line: line,
          sub: 'cousin',
          sex: kinAtoms[a2]!.sex,
          ord: null,
        );
      }
      if (kinUpAtoms.contains(a2)) {
        // 同一父母的兄弟姐妹共享父母 → 归并成直系祖辈（[up, sibling, up] → [up, up]）
        final ups = <String>[a0, a2];
        for (var i = 3; i < chain.length; i++) {
          if (!kinUpAtoms.contains(chain[i])) return null;
        }
        for (var i = 3; i < chain.length; i++) {
          ups.add(chain[i]);
        }
        return KinDesc(
          gen: ups.length,
          line: ups[0] == 'f' ? 'pat' : 'mat',
          sub: 'anc',
          ups: ups,
          sex: ups[ups.length - 1] == 'f' ? 1 : 0,
          ord: null,
        );
      }
      return null;
    }
    return null;
  }

  // ② 同辈血亲（兄弟姐妹）
  if (kinSibAtoms.contains(a0)) {
    final sib = kinAtoms[a0]!;
    final rest = chain.length > 1 ? chain.sublist(1) : const <String>[];
    if (rest.isEmpty) {
      return KinDesc(
        gen: 0,
        line: 'self',
        sub: 'sib',
        sex: sib.sex,
        ord: sib.ord,
      );
    }
    final a1 = rest[0];
    if (kinDownAtoms.contains(a1)) {
      // 侄 / 外甥
      // ⚠️ **链必须被完整消费**：本分支只认 2 段（sibling, down）。
      if (rest.length > 1) return null;
      // ⚠️ baseOrd：**中间那代（哥哥 / 弟弟）的长幼** —— 反向称呼要用它定
      //   「伯父 / 叔叔」→ 不带这个信息就只能两个都列。
      return KinDesc(
        gen: -1,
        line: 'self',
        sub: sib.sex == 1 ? 'nephew' : 'nephew_m',
        sex: kinAtoms[a1]!.sex,
        ord: null,
        baseOrd: sib.ord,
      );
    }
    if (kinSpouseAtoms.contains(a1)) {
      // ⚠️ **链必须被完整消费**：本分支只认 2 段（sibling, spouse）。
      if (rest.length > 1) return null;
      return KinDesc(
        gen: 0,
        line: 'self',
        sub: 'sib_w',
        sex: kinAtoms[a1]!.sex,
        ord: sib.ord,
        baseSex: sib.sex,
      );
    }
    if (kinSibAtoms.contains(a1)) {
      // 兄弟姐妹的兄弟姐妹 → 可能是自己，也可能是兄弟姐妹（长幼未知）
      // ⚠️ **链必须被完整消费**：本分支只认 2 段（sibling, sibling）。
      if (rest.length > 1) return null;
      return KinDesc(
        gen: 0,
        line: 'self',
        sub: 'sib_amb',
        sex: sib.sex,
        ord: null,
      );
    }
    return null;
  }

  // ③ 子女
  if (kinDownAtoms.contains(a0)) {
    final rest = chain.length > 1 ? chain.sublist(1) : const <String>[];
    if (rest.isEmpty) {
      return KinDesc(
        gen: -1,
        line: 'self',
        sub: 'child',
        sex: kinAtoms[a0]!.sex,
        ord: null,
      );
    }
    final a1 = rest[0];
    if (kinDownAtoms.contains(a1)) {
      // ⚠️ **链必须被完整消费**：本分支只认 2 段（down, down）。
      if (rest.length > 1) return null;
      return KinDesc(
        gen: -2,
        line: 'self',
        sub: 'grandchild',
        sex: kinAtoms[a1]!.sex,
        ord: null,
        base: a0,
      );
    }
    if (kinSpouseAtoms.contains(a1)) {
      // ⚠️ **链必须被完整消费**：本分支只认 2 段（down, spouse）。
      if (rest.length > 1) return null;
      return KinDesc(
        gen: -1,
        line: 'self',
        sub: 'child_inlaw',
        sex: kinAtoms[a1]!.sex,
        ord: null,
        base: a0,
      );
    }
    return null;
  }

  // ④ 配偶
  if (kinSpouseAtoms.contains(a0)) {
    final rest = chain.length > 1 ? chain.sublist(1) : const <String>[];
    if (rest.isEmpty) {
      return KinDesc(
        gen: 0,
        line: 'self',
        sub: 'spouse',
        sex: kinAtoms[a0]!.sex,
        ord: null,
      );
    }
    final a1 = rest[0];
    if (kinUpAtoms.contains(a1)) {
      // ⚠️ **链必须被完整消费**：本分支只认 2 段（spouse, up）。
      if (rest.length > 1) return null;
      return KinDesc(
        gen: 1,
        line: 'self',
        sub: 'inlaw_parent',
        sex: kinAtoms[a1]!.sex,
        ord: null,
        base: a0,
      );
    }
    return null;
  }

  return null;
}

/// 关系描述 → 词条 id 列表（**算不出返回 null**）。
List<String>? kinTermIds(KinDesc desc) {
  switch (desc.sub) {
    case 'self':
      return const <String>['K.SELF'];
    case 'direct':
      if (desc.sex == 1) return const <String>['K.FATHER'];
      if (desc.sex == 0) return const <String>['K.MOTHER'];
      return const <String>['K.FATHER', 'K.MOTHER'];
    case 'anc':
      return <String>[kinAncTermId(desc.ups ?? const <String>[])];
    case 'collateral':
      return kinCollateralTermIds(desc.line, desc.sex, desc.ord);
    case 'collateral_w':
      if (desc.base == 'pat') {
        if (desc.ord == 'e') return const <String>['K.PAT_UNCLE_W_E'];
        if (desc.ord == 'y') return const <String>['K.PAT_UNCLE_W_Y'];
        return const <String>['K.PAT_UNCLE_W_E', 'K.PAT_UNCLE_W_Y'];
      }
      if (desc.base == 'jiu') return const <String>['K.JIU_UNCLE_W'];
      return const <String>[];
    case 'collateral_h':
      if (desc.base == 'gu') return const <String>['K.GU_AUNT_H'];
      if (desc.base == 'yi') return const <String>['K.YI_AUNT_H'];
      return const <String>[];
    case 'cousin':
      return kinCousinTermIds(desc.line, desc.sex, desc.ord);
    case 'sib':
      return kinSiblingTermIds(desc.sex, desc.ord);
    case 'sib_amb':
      return <String>[...kinSiblingTermIds(desc.sex, null), 'K.SELF'];
    case 'sib_w':
      if (desc.baseSex == 1) {
        if (desc.ord == 'e') return const <String>['K.SIB_M_W_E'];
        if (desc.ord == 'y') return const <String>['K.SIB_M_W_Y'];
        return const <String>['K.SIB_M_W_E', 'K.SIB_M_W_Y'];
      }
      if (desc.ord == 'e') return const <String>['K.SIB_F_H_E'];
      if (desc.ord == 'y') return const <String>['K.SIB_F_H_Y'];
      return const <String>['K.SIB_F_H_E', 'K.SIB_F_H_Y'];
    case 'nephew':
      if (desc.sex == 1) return const <String>['K.NEPHEW'];
      if (desc.sex == 0) return const <String>['K.NIECE'];
      return const <String>['K.NEPHEW', 'K.NIECE'];
    case 'nephew_m':
      if (desc.sex == 1) return const <String>['K.MAT_NEPHEW'];
      if (desc.sex == 0) return const <String>['K.MAT_NIECE'];
      return const <String>['K.MAT_NEPHEW', 'K.MAT_NIECE'];
    case 'child':
      if (desc.sex == 1) return const <String>['K.SON'];
      if (desc.sex == 0) return const <String>['K.DAUGHTER'];
      return const <String>['K.SON', 'K.DAUGHTER'];
    case 'grandchild':
      if (desc.base == 's') {
        if (desc.sex == 1) return const <String>['K.GRANDSON'];
        if (desc.sex == 0) return const <String>['K.GRANDDAUGHTER'];
        return const <String>['K.GRANDSON', 'K.GRANDDAUGHTER'];
      }
      if (desc.sex == 1) return const <String>['K.MAT_GRANDSON'];
      if (desc.sex == 0) return const <String>['K.MAT_GRANDDAUGHTER'];
      return const <String>['K.MAT_GRANDSON', 'K.MAT_GRANDDAUGHTER'];
    case 'spouse':
      if (desc.sex == 1) return const <String>['K.HUSBAND'];
      if (desc.sex == 0) return const <String>['K.WIFE'];
      return const <String>['K.HUSBAND', 'K.WIFE'];
    case 'inlaw_parent':
      if (desc.base == 'h') {
        if (desc.sex == 1) return const <String>['K.FATHER_IN_LAW'];
        if (desc.sex == 0) return const <String>['K.MOTHER_IN_LAW'];
        return const <String>['K.FATHER_IN_LAW', 'K.MOTHER_IN_LAW'];
      }
      if (desc.sex == 1) return const <String>['K.FATHER_IN_LAW_W'];
      if (desc.sex == 0) return const <String>['K.MOTHER_IN_LAW_W'];
      return const <String>['K.FATHER_IN_LAW_W', 'K.MOTHER_IN_LAW_W'];
    case 'child_inlaw':
      if (desc.sex == 1) return const <String>['K.SON_IN_LAW'];
      if (desc.sex == 0) return const <String>['K.DAUGHTER_IN_LAW'];
      return const <String>['K.SON_IN_LAW', 'K.DAUGHTER_IN_LAW'];
    case 'inlaw_sib':
      // 对方的「小叔子 / 大伯子 / 小舅子 / 大舅子」（我方性别决定
      // 「叔 / 姑」还是「舅 / 姨」）。
      // ⚠️ sex = -1（**我方性别未知**）→ **男女两套都要列**（只列一套 = 漏解）。
      final fem = desc.sex == 0;
      final unk = desc.sex == -1;
      List<String> pick(List<String> m, List<String> f) {
        if (fem) return f;
        if (unk) return <String>[...m, ...f];
        return m;
      }

      if (desc.baseSex == 1) {
        if (desc.ord == 'e') {
          return pick(
            const <String>['K.IW_SIB_M_E'],
            const <String>['K.IW_SIB_M_E_F'],
          );
        }
        if (desc.ord == 'y') {
          return pick(
            const <String>['K.IW_SIB_M_Y'],
            const <String>['K.IW_SIB_M_Y_F'],
          );
        }
        return pick(
          const <String>['K.IW_SIB_M_E', 'K.IW_SIB_M_Y'],
          const <String>['K.IW_SIB_M_E_F', 'K.IW_SIB_M_Y_F'],
        );
      }
      if (desc.ord == 'e') {
        return pick(
          const <String>['K.IW_SIB_F_E'],
          const <String>['K.IW_SIB_F_E_F'],
        );
      }
      if (desc.ord == 'y') {
        return pick(
          const <String>['K.IW_SIB_F_Y'],
          const <String>['K.IW_SIB_F_Y_F'],
        );
      }
      return pick(
        const <String>['K.IW_SIB_F_E', 'K.IW_SIB_F_Y'],
        const <String>['K.IW_SIB_F_E_F', 'K.IW_SIB_F_Y_F'],
      );
    default:
      return null;
  }
}

/// 长幼取反（**主答案是「年长」那一档** → 反向即「年幼」）。
///
/// ⚠️ ord 为 null（链上没写长幼）时，主答案取 E 档 → 反向取 Y 档。
String kinInvOrd(String ord) => ord == 'y' ? 'e' : 'y';

/// 反向描述（**对方叫我什么**）。
///
/// ⚠️ **可能返回 2 个**：长幼未知时（「兄弟」「堂哥」都可能是年长或年幼）
///   → 反向要把**两种读法的反向都算上**（否则会漏掉「哥哥」那一档）。
List<KinDesc>? kinReverseDesc(KinDesc desc, int mySex) {
  final me = (mySex == 0 || mySex == 1) ? mySex : kinSexUnknown;
  switch (desc.sub) {
    case 'direct':
      // 父母叫我 → 儿子 / 女儿（性别未知 → 两种都返回）
      return <KinDesc>[
        KinDesc(gen: -1, line: 'self', sub: 'child', sex: me, ord: null),
      ];
    case 'anc':
      final n = desc.gen;
      if (n == 1) {
        return <KinDesc>[
          KinDesc(gen: -1, line: 'self', sub: 'child', sex: me, ord: null),
        ];
      }
      if (n == 2) {
        final mat = desc.line == 'mat';
        return <KinDesc>[
          KinDesc(
            gen: -2,
            line: mat ? 'selfm' : 'self',
            sub: 'grandchild',
            sex: me,
            ord: null,
            base: mat ? 'd' : 's',
          ),
        ];
      }
      // 曾祖辈：反向**不支持**（两份独立实现对「外」挂在「曾」前还是后互相矛盾
      // → 如实留空，不猜）。
      return null;
    case 'collateral':
    case 'collateral_w':
      if (desc.line == 'pat' || desc.line == 'gu' || desc.base == 'pat') {
        return <KinDesc>[
          KinDesc(gen: -1, line: 'self', sub: 'nephew', sex: me, ord: null),
        ];
      }
      return <KinDesc>[
        KinDesc(gen: -1, line: 'self', sub: 'nephew_m', sex: me, ord: null),
      ];
    case 'collateral_h':
      if (desc.base == 'gu') {
        return <KinDesc>[
          KinDesc(gen: -1, line: 'self', sub: 'nephew', sex: me, ord: null),
        ];
      }
      return <KinDesc>[
        KinDesc(gen: -1, line: 'self', sub: 'nephew_m', sex: me, ord: null),
      ];
    case 'cousin':
      // 表兄弟姐妹叫我 → 同一条血缘线、年龄反过来、性别换成我方
      if (desc.ord == null) {
        return <KinDesc>[
          KinDesc(gen: 0, line: desc.line, sub: 'cousin', sex: me, ord: 'y'),
          KinDesc(gen: 0, line: desc.line, sub: 'cousin', sex: me, ord: 'e'),
        ];
      }
      return <KinDesc>[
        KinDesc(
          gen: 0,
          line: desc.line,
          sub: 'cousin',
          sex: me,
          ord: kinInvOrd(desc.ord!),
        ),
      ];
    case 'sib':
      // 兄弟姐妹叫我 → 同辈反过来、性别换成我方
      if (desc.ord == null) {
        return <KinDesc>[
          KinDesc(gen: 0, line: 'self', sub: 'sib', sex: me, ord: 'y'),
          KinDesc(gen: 0, line: 'self', sub: 'sib', sex: me, ord: 'e'),
        ];
      }
      return <KinDesc>[
        KinDesc(
          gen: 0,
          line: 'self',
          sub: 'sib',
          sex: me,
          ord: kinInvOrd(desc.ord!),
        ),
      ];
    case 'nephew':
      // 侄子辈叫我 → 我男：伯父 / 叔叔；我女：姑姑；性别未知 → 三者都列。
      // ⚠️ **长幼取自中间那代**（哥哥的儿子叫我叔叔，弟弟的儿子叫我伯父；
      //   中间那代是「兄弟」（长幼未知）→ 两个都列）。
      final patOrd = desc.baseOrd != null ? kinInvOrd(desc.baseOrd!) : null;
      if (me == 0) {
        return const <KinDesc>[
          KinDesc(gen: 1, line: 'pat', sub: 'collateral', sex: 0, ord: null),
        ];
      }
      if (me == -1) {
        return <KinDesc>[
          KinDesc(gen: 1, line: 'pat', sub: 'collateral', sex: 1, ord: patOrd),
          const KinDesc(
            gen: 1,
            line: 'pat',
            sub: 'collateral',
            sex: 0,
            ord: null,
          ),
        ];
      }
      return <KinDesc>[
        KinDesc(gen: 1, line: 'pat', sub: 'collateral', sex: 1, ord: patOrd),
      ];
    case 'nephew_m':
      // 外甥辈叫我 → 我男：舅舅；我女：姨妈；性别未知 → 两个都列。
      if (me == 0) {
        return const <KinDesc>[
          KinDesc(gen: 1, line: 'yi', sub: 'collateral', sex: 0, ord: null),
        ];
      }
      if (me == -1) {
        return const <KinDesc>[
          KinDesc(gen: 1, line: 'jiu', sub: 'collateral', sex: 1, ord: null),
          KinDesc(gen: 1, line: 'yi', sub: 'collateral', sex: 0, ord: null),
        ];
      }
      return const <KinDesc>[
        KinDesc(gen: 1, line: 'jiu', sub: 'collateral', sex: 1, ord: null),
      ];
    case 'child':
      // 我是他的孩子 → 他叫我爸爸 / 妈妈
      return <KinDesc>[
        KinDesc(
          gen: 1,
          line: me == 0 ? 'mat' : 'pat',
          sub: 'direct',
          sex: me,
          ord: null,
        ),
      ];
    case 'grandchild':
      return <KinDesc>[
        KinDesc(
          gen: 2,
          line: desc.base == 's' ? 'pat' : 'mat',
          sub: 'anc',
          ups: desc.base == 's'
              ? const <String>['f', 'f']
              : const <String>['m', 'f'],
          sex: me,
          ord: null,
        ),
      ];
    case 'spouse':
      return <KinDesc>[
        KinDesc(
          gen: 0,
          line: 'self',
          sub: 'spouse',
          sex: desc.sex == 1 ? 0 : (desc.sex == 0 ? 1 : -1),
          ord: null,
        ),
      ];
    case 'inlaw_parent':
      // 公公 / 婆婆（我配偶的父母）→ 他们叫我儿媳
      if (desc.base == 'h') {
        return const <KinDesc>[
          KinDesc(
            gen: -1,
            line: 'self',
            sub: 'child_inlaw',
            sex: 0,
            ord: null,
            base: 's',
          ),
        ];
      }
      // 岳父 / 岳母 → 他们叫我女婿（我是男）或儿媳（我是女）
      return <KinDesc>[
        KinDesc(
          gen: -1,
          line: 'self',
          sub: 'child_inlaw',
          sex: me,
          ord: null,
          base: me == 0 ? 'd' : 's',
        ),
      ];
    case 'sib_w':
      // 嫂子 / 姐夫 …… → 对方叫我小叔子 / 大伯子 / 小舅子 / 大舅子
      return <KinDesc>[
        KinDesc(
          gen: 0,
          line: 'self',
          sub: 'inlaw_sib',
          sex: me,
          ord: desc.ord,
          baseSex: desc.baseSex,
        ),
      ];
    case 'child_inlaw':
      // 儿媳（我儿子的妻子）→ 她叫我公公 / 婆婆
      // 女婿（我女儿的丈夫）→ 他叫我岳父 / 岳母
      return <KinDesc>[
        KinDesc(
          gen: 1,
          line: 'self',
          sub: 'inlaw_parent',
          sex: me,
          ord: null,
          base: desc.base == 's' ? 'h' : 'w',
        ),
      ];
    default:
      return null;
  }
}

/// 解析关系链 → 称谓。
///
/// [chainInput] 链（`List<String>` 或 `"f,xb"` 逗号串）。
/// [mySex] 我方性别（1 男 / 0 女 / **-1 未知**；其它值按未知处理）。
///
/// 返回**与原 JS 同形**的结果 Map：
/// 失败 → `{ok: false, err: <错误码>}`；成功 → `{ok: true, gen, line, sub, sex,
/// ord, termIds, reverseIds, reverseOk, chain, mySex}`。
Map<String, dynamic> kinResolve(
  Object? chainInput, {
  int mySex = kinSexUnknown,
}) {
  final me = (mySex == 0 || mySex == 1) ? mySex : kinSexUnknown;

  final List<String> chain;
  if (chainInput is List) {
    chain = chainInput.map((Object? e) => e.toString()).toList();
  } else if (chainInput is String) {
    chain = chainInput
        .split(',')
        .map((String s) => s.trim())
        .where((String s) => s.isNotEmpty)
        .toList();
  } else {
    return <String, dynamic>{'ok': false, 'err': kinErrChain};
  }

  for (final atom in chain) {
    if (!kinAtoms.containsKey(atom)) {
      return <String, dynamic>{'ok': false, 'err': kinErrAtom};
    }
  }
  if (chain.length > kinMaxDepth) {
    return <String, dynamic>{'ok': false, 'err': kinErrDepth};
  }

  final desc = kinDescribe(chain);
  if (desc == null) {
    return <String, dynamic>{'ok': false, 'err': kinErrUnsupported};
  }

  final termIds = kinTermIds(desc);
  if (termIds == null || termIds.isEmpty) {
    return <String, dynamic>{'ok': false, 'err': kinErrUnsupported};
  }

  // ⚠️ **词表里没有这个称呼 → 如实报错，不给空白**：词表只到**曾祖辈**
  //   （3 层），而最大层数是 4 → 「爸爸的爸爸的爸爸的爸爸」算得出 id
  //   `K.ANC_FFFF`，但**词表里没有这一条** → 真机会渲染成**一片空白**。
  //   → **算得出 id ≠ 算得出称呼** → 以词表为准。
  // ⚠️ 必须判「键不存在」，不能判「值为假」 —— 「自己」（`K.SELF`）的规范链
  //   是**空串** → 用 falsy 判断会把**自己**误判成「词表里没有」。
  for (final id in termIds) {
    if (!kinRoleChains.containsKey(id)) {
      return <String, dynamic>{'ok': false, 'err': kinErrUnsupported};
    }
  }

  final rdescs = kinReverseDesc(desc, me);
  final reverseIds = <String>[];
  if (rdescs != null) {
    for (final rd in rdescs) {
      final ids = kinTermIds(rd) ?? const <String>[];
      for (final id in ids) {
        // ⚠️ 同上：反向的词条也必须在词表里 → 不在就**跳过**
        // （宁可少一档，也不给空白）。
        if (!kinRoleChains.containsKey(id)) continue;
        if (!reverseIds.contains(id)) reverseIds.add(id);
      }
    }
  }

  // 关系链：取第一个词条 id 的规范链
  final roleChain = kinRoleChains[termIds[0]]!;

  return <String, dynamic>{
    'ok': true,
    'gen': desc.gen,
    'line': desc.line,
    'sub': desc.sub,
    'sex': desc.sex,
    'ord': desc.ord,
    'termIds': termIds,
    'reverseIds': reverseIds,
    'reverseOk': rdescs != null,
    'chain': roleChain,
    'mySex': me,
  };
}

/// 词条 id → 规范关系链（供「按称呼反查」用；取不到给空串）。
String kinChainOfTerm(String termId) => kinRoleChains[termId] ?? '';
