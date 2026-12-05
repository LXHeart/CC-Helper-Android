/// A complete, editable example for a first conversation.
class StarterScenario {
  /// Creates a scenario without submitting or storing it.
  const StarterScenario(this.id, this.title, this.draft);

  /// Stable scenario identifier, also used by the view's action key.
  final String id;

  /// Short name of the real action demonstrated by this example.
  final String title;

  /// Complete sentence to copy into the editable composer.
  final String draft;
}

/// Local examples deliberately use the rule parser's supported sentence forms.
/// An expiry example includes the full production date so it can be saved
/// without a model-assisted follow-up.
List<StarterScenario> starterScenarios({
  required bool fullConversation,
  required DateTime today,
}) => <StarterScenario>[
  const StarterScenario('ledger', '记一笔花销', '记一笔午餐 35'),
  if (fullConversation)
    const StarterScenario('todo', '记一件要做的事', '明天记得取快递')
  else
    const StarterScenario('weight', '记一次体重', '今天 67.5 公斤'),
  StarterScenario(
    'expiry',
    '记一件物品的期限',
    '牛奶生产日期${today.year}年${today.month}月${today.day}日保质期7天',
  ),
];
