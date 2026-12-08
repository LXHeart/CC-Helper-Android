import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/settings_widgets.dart';
import '../tokens/app_tokens.dart';
import '../widgets/line_icons.dart';
import 'brand_card.dart';
import 'brand_image_channel.dart';
import 'brand_models.dart';
import 'brand_preferences.dart';

/// Separate avatar and conversation-icon controls, with preview before saving.
class BrandPersonalizationPage extends ConsumerStatefulWidget {
  /// Opens the same personalization page from settings or the hub pencil.
  const BrandPersonalizationPage({super.key});

  @override
  ConsumerState<BrandPersonalizationPage> createState() =>
      _BrandPersonalizationPageState();
}

class _BrandPersonalizationPageState
    extends ConsumerState<BrandPersonalizationPage> {
  bool _busy = false;
  String? _feedback;
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    final appearance = ref.watch(brandAppearanceProvider);
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: tokens.color('bg'),
        appBar: const SettingsTopBar(title: '头像与图标'),
        body: SafeArea(
          child: appearance.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text('头像与图标设置读取失败'),
                  TextButton(
                    onPressed: () =>
                        ref.read(brandAppearanceProvider.notifier).retry(),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ),
            data: (saved) => _body(saved, tokens),
          ),
        ),
      ),
    );
  }

  Widget _body(BrandAppearance saved, AppTokenSet tokens) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
    children: <Widget>[
      Text('给 CC 换个形象。', style: TextStyle(color: tokens.color('sub'))),
      const SizedBox(height: 16),
      LayoutBuilder(
        builder: (context, constraints) {
          final cards = <Widget>[
            _imageChoice(
              tokens,
              saved,
              BrandImageRole.avatar,
              '入口页头像',
              '也用于语音录制头像',
              '更换头像',
            ),
            _imageChoice(
              tokens,
              saved,
              BrandImageRole.chatIcon,
              '对话顶部图标',
              '点开即可进入功能页',
              '更换图标',
            ),
          ];
          if (constraints.maxWidth < 300 ||
              MediaQuery.textScalerOf(context).scale(14) > 21) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                cards[0],
                const SizedBox(height: 12),
                cards[1],
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: cards[0]),
              const SizedBox(width: 12),
              Expanded(child: cards[1]),
            ],
          );
        },
      ),
      SettingsGroup(
        children: <Widget>[
          SettingsRow(
            title: '与头像一致',
            description: '对话顶部图标跟随头像变化',
            showChevron: false,
            onTap: _busy ? null : () => _setLinked(!saved.sameAsAvatar),
            trailing: Switch(
              key: const Key('brand-sync'),
              value: saved.sameAsAvatar,
              onChanged: _busy ? null : _setLinked,
            ),
          ),
        ],
      ),
      if (_feedback != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _feedback!,
              key: const Key('brand-save-feedback'),
              style: TextStyle(color: tokens.color(_failed ? 'danger' : 'sub')),
            ),
          ),
        ),
      const SizedBox(height: 24),
      Text('对话中的效果', style: TextStyle(color: tokens.color('sub'))),
      const SizedBox(height: 12),
      Container(
        height: 190,
        decoration: BoxDecoration(
          color: tokens.color('bg-chat'),
          borderRadius: BorderRadius.all(tokens.radius('r-xl')),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: <Widget>[
            Positioned(
              left: 18,
              right: 36,
              top: 40,
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: tokens.color('block'),
                  borderRadius: BorderRadius.all(tokens.radius('r-blk')),
                ),
                child: Text(
                  '已经帮你记下了。\n需要的时候，随时来找我。',
                  style: TextStyle(color: tokens.color('sub'), height: 1.8),
                ),
              ),
            ),
            const Positioned(
              top: 14,
              left: 0,
              right: 0,
              child: Center(
                child: BrandCard(size: 70, role: BrandImageRole.chatIcon),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text(
        '图标保持圆角方形，下方不显示文字。\n选择新图片后，先预览再使用。',
        style: TextStyle(color: tokens.color('sub'), fontSize: 13, height: 1.7),
      ),
      const SizedBox(height: 24),
      OutlinedButton(
        key: const Key('brand-restore-defaults'),
        onPressed: _busy
            ? null
            : () => _save(
                ref.read(brandAppearanceProvider.notifier).restoreDefaults,
                '已恢复默认形象。',
              ),
        child: const Text('恢复默认形象'),
      ),
    ],
  );

  Widget _imageChoice(
    AppTokenSet tokens,
    BrandAppearance saved,
    BrandImageRole role,
    String title,
    String description,
    String action,
  ) => Container(
    padding: const EdgeInsets.fromLTRB(8, 20, 8, 12),
    decoration: BoxDecoration(
      color: tokens.color('card'),
      borderRadius: BorderRadius.all(tokens.radius('r-xl')),
    ),
    child: Column(
      children: <Widget>[
        BrandCard(size: 76, role: role),
        const SizedBox(height: 14),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(
          description,
          textAlign: TextAlign.center,
          style: TextStyle(color: tokens.color('sub'), fontSize: 12),
        ),
        const SizedBox(height: 8),
        TextButton(
          key: Key('brand-change-${role.name}'),
          onPressed: _busy ? null : () => _choose(role, saved.imageFor(role)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const LineIcon('edit', size: 15),
              const SizedBox(width: 6),
              Text(action),
            ],
          ),
        ),
      ],
    ),
  );

  Future<void> _setLinked(bool value) => _save(
    () => ref.read(brandAppearanceProvider.notifier).setSameAsAvatar(value),
    value ? '对话顶部图标已跟随头像。' : '现在可以分别设置头像与图标。',
  );

  Future<void> _save(Future<bool> Function() operation, String success) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    final saved = await operation();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = !saved;
      _feedback = saved ? success : '未能保存，请重试；原来的设置已保留。';
    });
  }

  Future<void> _choose(BrandImageRole role, BrandImageSource initial) async {
    if (_busy) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final channel = ref.read(brandImageChannelProvider);
    final notifier = ref.read(brandAppearanceProvider.notifier);
    final imported = <String>{};
    setState(() {
      _busy = true;
      _feedback = null;
    });
    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => _BrandImageSheet(
        role: role,
        initial: initial,
        channel: channel,
        imported: imported,
        onApply: (image) => notifier.setImage(role, image),
      ),
    );
    // A cancelled/replaced import is a private file too, never a cache URI.
    // Delete only candidates that did not become either persisted choice.
    final keep = container
        .read(brandAppearanceProvider)
        .asData
        ?.value
        .imagePaths;
    if (keep != null) {
      for (final path in imported.difference(keep)) {
        await channel.discardImage(path);
      }
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = false;
      _feedback = applied == true ? '已保存，新形象已生效。' : null;
    });
  }
}

class _BrandImageSheet extends StatefulWidget {
  const _BrandImageSheet({
    required this.role,
    required this.initial,
    required this.channel,
    required this.imported,
    required this.onApply,
  });

  final BrandImageRole role;
  final BrandImageSource initial;
  final BrandImageChannel channel;
  final Set<String> imported;
  final Future<bool> Function(BrandImageSource) onApply;

  @override
  State<_BrandImageSheet> createState() => _BrandImageSheetState();
}

class _BrandImageSheetState extends State<_BrandImageSheet> {
  late BrandImageSource _draft = widget.initial;
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return PopScope(
      canPop: !_busy,
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .9,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  widget.role == BrandImageRole.avatar ? '更换入口页头像' : '更换对话顶部图标',
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 20),
                Center(
                  child: BrandCard(
                    key: const Key('brand-draft-preview'),
                    size: 112,
                    source: _draft,
                  ),
                ),
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  spacing: 8,
                  runSpacing: 12,
                  children: <Widget>[
                    for (final kind in <BrandImageKind>[
                      BrandImageKind.card,
                      BrandImageKind.wordmark,
                      BrandImageKind.spark,
                    ])
                      _option(kind, tokens),
                  ],
                ),
                const SizedBox(height: 16),
                TextButton.icon(
                  key: const Key('brand-pick-photo'),
                  onPressed: _busy ? null : _pickPhoto,
                  icon: const LineIcon('image', size: 20),
                  label: Text(_busy ? '正在处理…' : '从相册选择'),
                ),
                Text(
                  '图片会居中裁成正方形并保存在本机。',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tokens.color('sub'), fontSize: 13),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        key: const Key('brand-image-error'),
                        style: TextStyle(color: tokens.color('danger')),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextButton(
                        key: const Key('brand-image-cancel'),
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(false),
                        child: const Text('取消'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        key: const Key('brand-image-apply'),
                        onPressed: _busy ? null : _apply,
                        child: const Text('使用这张'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _option(BrandImageKind kind, AppTokenSet tokens) {
    final selected = _draft.kind == kind;
    final label = switch (kind) {
      BrandImageKind.card => '默认形象',
      BrandImageKind.wordmark => 'CC 字标',
      _ => '简洁星形',
    };
    return Semantics(
      selected: selected,
      child: TextButton(
        key: Key('brand-option-${kind.name}'),
        onPressed: _busy
            ? null
            : () => setState(() {
                _draft = BrandImageSource(kind);
                _error = null;
              }),
        style: TextButton.styleFrom(
          backgroundColor: selected ? tokens.color('blue-bg') : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(tokens.radius('r-sm')),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            BrandCard(size: 52, source: BrandImageSource(kind)),
            const SizedBox(height: 8),
            Text(label),
          ],
        ),
      ),
    );
  }

  Future<void> _pickPhoto() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final image = await widget.channel.pickImage();
      if (image?.path != null) widget.imported.add(image!.path!);
      if (!mounted) {
        if (image?.path != null) {
          await widget.channel.discardImage(image!.path!);
        }
        return;
      }
      if (image != null) setState(() => _draft = image);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is PlatformException && error.message != null
            ? error.message!
            : '没有读取到可用图片，请重新选择。';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final saved = await widget.onApply(_draft);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!saved) _error = '未能保存图片，请重试；原来的设置已保留。';
    });
    if (saved) Navigator.of(context).pop(true);
  }
}
