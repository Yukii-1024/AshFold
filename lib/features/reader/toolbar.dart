import 'package:material_ui/material_ui.dart';

import '../../common/l10n.dart';
import '../annotation/mark.dart';
import '../annotation/tools.dart';
import 'reading_tab.dart';

Widget readerIconButton(
  BuildContext context,
  IconData icon,
  String label,
  VoidCallback? onPressed, {
  bool active = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  return IconButton(
    tooltip: label,
    icon: Icon(icon, size: 20),
    onPressed: onPressed,
    color: active ? scheme.primary : null,
    style: active
        ? IconButton.styleFrom(backgroundColor: scheme.primaryContainer)
        : null,
  );
}

Future<void> showPageJumpDialog(BuildContext context, ReadingTab tab) async {
  var value = tab.position.page.toString();
  final form = GlobalKey<FormState>();
  final count = tab.paper.pages;
  final page = await showDialog<int>(
    context: context,
    builder: (context) {
      void submit() {
        if (form.currentState!.validate()) {
          Navigator.pop(context, int.parse(value));
        }
      }

      return AlertDialog(
        title: Text(context.tr('跳转至页', 'Go to page')),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            initialValue: value,
            selectAllOnFocus: true,
            keyboardType: TextInputType.number,
            onChanged: (v) => value = v,
            onFieldSubmitted: (_) => submit(),
            validator: (v) {
              final n = int.tryParse(v ?? '');
              return n == null || n < 1 || n > count ? '1 – $count' : null;
            },
            decoration: InputDecoration(suffixText: '/ $count'),
          ),
        ),
        actions: [
          TextButton(onPressed: submit, child: Text(context.tr('跳转', 'Go'))),
        ],
      );
    },
  );
  if (page != null && context.mounted && tab.ready) {
    tab.jump(page: page);
  }
}

/// Compact inline pen & undo/redo capsule embedded inside the single reader bar.
class ReaderToolCapsule extends StatelessWidget {
  const ReaderToolCapsule({
    super.key,
    required this.tab,
    required this.tools,
    required this.onSelectTool,
    required this.onToolsChanged,
  });

  final ReadingTab tab;
  final Tools tools;
  final ValueChanged<Tool> onSelectTool;
  final VoidCallback onToolsChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xffedf0ee),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tool in Tool.values)
            ToolButton(
              tool,
              tools,
              onSelectTool,
              onStyleChanged: onToolsChanged,
              compact: true,
            ),
          Container(
            width: 1,
            height: 20,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            color: const Color(0xffd5dad7),
          ),
          IconButton(
            tooltip: context.tr('撤销', 'Undo'),
            style: IconButton.styleFrom(
              minimumSize: const Size.square(36),
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.undo, size: 19),
            onPressed: tab.canUndo ? tab.undo : null,
          ),
          IconButton(
            tooltip: context.tr('重做', 'Redo'),
            style: IconButton.styleFrom(
              minimumSize: const Size.square(36),
              padding: EdgeInsets.zero,
            ),
            icon: const Icon(Icons.redo, size: 19),
            onPressed: tab.canRedo ? tab.redo : null,
          ),
        ],
      ),
    );
  }
}

class QuickToolsBar extends StatelessWidget {
  const QuickToolsBar({
    super.key,
    required this.tools,
    required this.onSelectTool,
    required this.onToolsChanged,
  });

  final Tools tools;
  final ValueChanged<Tool> onSelectTool;
  final VoidCallback onToolsChanged;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: tools.left ? Alignment.centerLeft : Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xfff9faf8),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xffdfe3e0)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 12,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!tools.collapsed) ...[
                    for (final t in tools.pins)
                      ToolButton(
                        t,
                        tools,
                        onSelectTool,
                        onStyleChanged: onToolsChanged,
                      ),
                    readerIconButton(
                      context,
                      Icons.more_horiz,
                      context.tr('定制快捷栏', 'Customize quick tools'),
                      () => editQuickTools(context, tools, onToolsChanged),
                    ),
                  ],
                  readerIconButton(
                    context,
                    tools.collapsed ? Icons.expand_more : Icons.expand_less,
                    context.tr('展开或收起', 'Expand or collapse'),
                    () {
                      tools.collapsed = !tools.collapsed;
                      onToolsChanged();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
