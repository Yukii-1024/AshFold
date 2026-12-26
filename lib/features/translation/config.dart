import 'package:material_ui/material_ui.dart';

import '../../common/l10n.dart';
import '../../storage/library_db.dart';
import 'translator.dart';

String failureText(BuildContext context, Failure error) => switch (error) {
  Failure.storage => context.tr(
    '无法访问安全存储，请解锁系统密钥环',
    'Unlock the system keyring to access credentials',
  ),
  Failure.config => context.tr(
    '请检查服务地址、密钥和模型',
    'Check Base URL, key and model',
  ),
  Failure.tooLong => context.tr('请只选一个单词或短语', 'Select a word or short phrase'),
  Failure.network => context.tr(
    '连接失败，请检查网络',
    'Connection failed. Check the network',
  ),
  Failure.service => context.tr('翻译服务暂不可用', 'Translation service unavailable'),
  Failure.response => context.tr('未收到有效翻译', 'Invalid model response'),
};

Future<void> configure(BuildContext context, LibraryDb db) async {
  Translator? current;
  Failure? initialError;
  var canClear = false;
  try {
    canClear = (await db.settings())['translationConfigured'] == true;
    current = await Translator.load(db);
  } on Failure catch (e) {
    initialError = e;
  } catch (_) {
    initialError = Failure.storage;
  }
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => _Config(
      db,
      current,
      initialError: initialError,
      canClear: canClear || current != null,
    ),
  );
}

class _Config extends StatefulWidget {
  const _Config(
    this.db,
    this.current, {
    this.initialError,
    this.canClear = false,
  });
  final LibraryDb db;
  final Translator? current;
  final Failure? initialError;
  final bool canClear;
  @override
  State<_Config> createState() => _ConfigState();
}

class _ConfigState extends State<_Config> {
  late final base = TextEditingController(text: widget.current?.base);
  late final key = TextEditingController(text: widget.current?.key);
  late final model = TextEditingController(text: widget.current?.model);
  late Failure? error = widget.initialError;
  bool busy = false;
  @override
  void dispose() {
    base.dispose();
    key.dispose();
    model.dispose();
    super.dispose();
  }

  Future<void> save({bool clear = false}) async {
    if (busy) return;
    final config = Translator(
      base.text.trim(),
      key.text.trim(),
      model.text.trim(),
    );
    if (!clear && !config.valid) {
      setState(() => error = Failure.config);
      return;
    }
    setState(() => busy = true);
    try {
      if (clear) {
        await Translator.clear(widget.db);
      } else {
        await config.save(widget.db);
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = Failure.storage;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('翻译服务', 'Translation service')),
    scrollable: true,
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.tr(
              '仅在使用翻译笔时发送选词和所在句。',
              'Only the selected text and its sentence are sent when translating.',
            ),
          ),
          TextField(
            controller: base,
            onChanged: (value) {
              if (widget.current != null &&
                  key.text == widget.current!.key &&
                  value.trim() != widget.current!.base) {
                key.clear();
              }
            },
            decoration: const InputDecoration(
              labelText: 'Base URL',
              hintText: 'https://…/v1',
            ),
          ),
          TextField(
            controller: key,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'API Key'),
          ),
          TextField(
            controller: model,
            decoration: const InputDecoration(labelText: 'Model'),
          ),
          if (error != null)
            Text(
              failureText(context, error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    ),
    actions: [
      if (widget.canClear)
        TextButton(
          onPressed: busy ? null : () => save(clear: true),
          child: Text(context.tr('清除配置', 'Clear')),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.tr('取消', 'Cancel')),
      ),
      FilledButton(
        onPressed: busy ? null : save,
        child: Text(context.tr('保存', 'Save')),
      ),
    ],
  );
}
