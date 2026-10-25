/**
 * P8 百宝箱 · 亲戚关系计算器页（`pages/kit/kinship`）
 * ============================================================================
 * - 一层层叠关系 → **我该叫他/她什么** · **他/她该叫我什么** · 关系链文字。
 * - 判据一律走 L1（`utils/kit.js`）：`kinshipResolve`
 *   （归并 / 辈分差 / 血缘线 / 结构角色 → 词条 id）。
 *   ⚠️ **页面层不得自己算称谓**（不自己判伯/叔/堂/表、不自己翻长幼）→ 一律走 L1。
 * - ⚠️ **页面层零中文字面量**（A5 断言）：词条 id → 中文在 `i18n/kinship-data.js`；
 *   页面只做「id → 中文」的查表，**不新增任何中文词条**。
 * - ⚠️ **零出网 / 零权限 / 零存储**：纯计算，不落盘任何输入。
 */
const kit = require("../../utils/kit.js");
const i18n = require("../../i18n/index.js");
const fmt = require("../../utils/format.js");

/**
 * 关系选项（原子键）。
 * ⚠️ **键必须与 L1 的 `KIN_ATOMS` 一致**（守卫钉死）；显示文案取 `L.kinship.atoms`。
 */
const STEP_KEYS = ["f", "m", "ob", "lb", "os", "ls", "xb", "xs", "h", "w", "s", "d"];

/** 性别选项的取值（0=不限 → L1 的 -1；1=男 → 1；2=女 → 0）。 */
const SEX_VALUES = [-1, 1, 0];

Page({
  data: {
    L: {},
    /** 关系选项（{id 原子键, label 中文}）。 */
    steps: [],
    /** 已叠的关系链（原子键数组）。 */
    chain: [],
    /** 已叠关系链的展示项（{id, label}）。 */
    chainItems: [],
    /** 性别索引（0 不限 / 1 男 / 2 女）。 */
    sexIdx: 0,
    sexNames: [],
    /** 结果。 */
    hasResult: false,
    terms: [],
    reverseTerms: [],
    reverseNone: false,
    chainText: "",
    callLabel: "",
    reverseLabel: "",
    err: "",
    /** 反查。 */
    searchText: "",
    searchHit: ""
  },

  onLoad(){
    const L = i18n.ns("kit");
    const A = L.kinship.atoms;
    this.setData({
      L: L,
      steps: STEP_KEYS.map(function(k){ return { id: k, label: A[k] }; }),
      sexNames: [L.kinship.sexAny, L.kinship.sexMale, L.kinship.sexFemale]
    });
    // ⚠️ **标题取目录项的 i18n 名**（与开发者工具页同一套做法 → 不另写一份标题映射）
    fmt.setNavTitle("kit.items.kinship.name");
  },

  /** 换性别 → 重算（性别影响「他该叫我」的措辞）。 */
  onSex(e){
    const idx = Number(e.currentTarget.dataset.idx);
    if (isNaN(idx)) return;
    this.setData({ sexIdx: idx });
    this.compute();
  },

  /** 叠一层关系。 */
  onStep(e){
    const id = e.currentTarget.dataset.id;
    if (!id) return;
    const chain = this.data.chain.concat([id]);
    if (chain.length > kit.KIN_MAX_DEPTH){
      this.setData({ err: this.data.L.kinship.errDepth, hasResult: false, terms: [], reverseTerms: [] });
      return;
    }
    this.setData({ chain: chain, err: "" });
    this.compute();
  },

  /** 删掉链上的第 i 层。 */
  onDel(e){
    const i = Number(e.currentTarget.dataset.i);
    if (isNaN(i) || i < 0 || i >= this.data.chain.length) return;
    const chain = this.data.chain.slice();
    chain.splice(i, 1);
    this.setData({ chain: chain, err: "", searchHit: "" });
    this.compute();
  },

  /** 撤销最后一层。 */
  onUndo(){
    if (!this.data.chain.length) return;
    const chain = this.data.chain.slice();
    chain.pop();
    this.setData({ chain: chain, err: "", searchHit: "" });
    this.compute();
  },

  /** 清空。 */
  onReset(){
    this.setData({
      chain: [], chainItems: [], terms: [], reverseTerms: [],
      hasResult: false, err: "", chainText: "", reverseNone: false,
      searchText: "", searchHit: ""
    });
  },

  /** 算一遍（**一切都走 L1**）。 */
  compute(){
    const L = this.data.L;
    const A = L.kinship.atoms;
    const chain = this.data.chain;

    this.setData({
      chainItems: chain.map(function(k){ return { id: k, label: A[k] }; })
    });

    if (!chain.length){
      this.setData({
        hasResult: false, terms: [], reverseTerms: [],
        err: "", chainText: "", reverseNone: false
      });
      return;
    }

    const res = kit.kinshipResolve(chain, { mySex: SEX_VALUES[this.data.sexIdx] });
    if (!res.ok){
      this.setData({
        hasResult: false, terms: [], reverseTerms: [],
        err: L.kinship.err[res.err] || L.kinship.errUnsupported,
        chainText: "", reverseNone: false
      });
      return;
    }

    const terms = res.termIds.map(function(id){ return L.kinship.terms[id]; }).filter(Boolean);
    const reverseTerms = res.reverseIds.map(function(id){ return L.kinship.terms[id]; }).filter(Boolean);

    // 关系链：**用 L1 归一化后的规范链**（不是用户点出来的原链）→
    //   「爸爸的哥哥的妈妈」归并成「爸爸的妈妈」→ 用户看得懂为什么是「奶奶」。
    const chainText = res.chain
      ? res.chain.split(",").map(function(k){ return A[k]; }).join(L.kinship.join)
      : "";

    const fem = res.sex === 0;
    this.setData({
      hasResult: true,
      terms: terms,
      reverseTerms: reverseTerms,
      reverseNone: !res.reverseOk || reverseTerms.length === 0,
      chainText: chainText,
      callLabel: fem ? L.kinship.callTitleF : L.kinship.callTitle,
      reverseLabel: fem ? L.kinship.reverseTitleF : L.kinship.reverseTitle,
      err: ""
    });
  },

  /** 反查输入框。 */
  onSearchInput(e){
    this.setData({ searchText: e.detail.value });
  },

  /**
   * 按称呼反查：「伯父」→ 词条 id → L1 的规范链 → 填进链里重算。
   * ⚠️ **中文 → 词条 id 的映射在 i18n**（`terms` 反查 + `aliases`）；
   *   **词条 id → 链在 L1**（`kinshipChainOfTerm`）→ 页面不自己编链。
   */
  onSearch(){
    const L = this.data.L;
    const q = String(this.data.searchText || "").trim();
    if (!q){ this.setData({ searchHit: "" }); return; }

    let termId = L.kinship.aliases[q] || "";
    if (!termId){
      const keys = Object.keys(L.kinship.terms);
      for (let i = 0; i < keys.length; i++){
        if (L.kinship.terms[keys[i]] === q){ termId = keys[i]; break; }
      }
    }
    if (!termId){ this.setData({ searchHit: "" }); return; }

    const chainStr = kit.kinshipChainOfTerm(termId);
    const chain = chainStr ? chainStr.split(",") : [];
    this.setData({ chain: chain, err: "", searchHit: L.kinship.terms[termId] || termId });
    this.compute();
  }
});
