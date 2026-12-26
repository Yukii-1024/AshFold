import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../common/l10n.dart';
import 'mark.dart';

extension ToolLabels on BuildContext {
  String toolName(Tool t) => switch (t) {
    Tool.read => tr('阅读手势', 'Read'),
    Tool.ink => tr('钢笔', 'Pen'),
    Tool.focus => tr('智能荧光笔', 'Smart highlight'),
    Tool.question => tr('疑问标注', 'Question'),
    Tool.free => tr('自由荧光笔', 'Free highlight'),
    Tool.translate => tr('划词翻译', 'Translate'),
    Tool.erase => tr('橡皮擦', 'Eraser'),
  };
}

IconData toolIcon(Tool t) => switch (t) {
  Tool.read => Icons.pan_tool_outlined,
  Tool.ink => Icons.edit_outlined,
  Tool.focus => Icons.border_color_outlined,
  Tool.question => Icons.help_outline,
  Tool.free => Icons.brush_outlined,
  Tool.translate => Icons.translate,
  Tool.erase => Icons.auto_fix_normal_outlined,
};

class Tools {
  Tools(Map<String, dynamic> saved) {
    final byName = Tool.values.asNameMap();
    if (saved['pins'] is List) {
      pins = [
        for (final name in saved['pins'])
          if (name is String && byName[name] != null) byName[name]!,
      ];
    }
    for (final t in colors.keys) {
      final c = saved[t.name];
      if (c is int) colors[t] = c;
    }
    final savedTool = saved['tool'];
    tool = (savedTool is String ? byName[savedTool] : null) ?? Tool.read;
    ink = (saved['inkWidth'] as num?)?.toDouble() ?? ink;
    free = (saved['freeWidth'] as num?)?.toDouble() ?? free;
    opacity = (saved['opacity'] as num?)?.toDouble() ?? opacity;
    if (saved['left'] is bool) left = saved['left'];
    if (saved['collapsed'] is bool) collapsed = saved['collapsed'];
  }

  Tool tool = Tool.read;
  var pins = [Tool.ink, Tool.focus, Tool.question, Tool.translate, Tool.erase];
  final colors = {
    Tool.ink: 0xff243b63,
    Tool.focus: 0xffffc533,
    Tool.question: 0xffeb7281,
    Tool.free: 0xff49bd9e,
  };
  double ink = 1.8, free = 13, opacity = .36;
  bool left = false, collapsed = false;

  double get width => tool == Tool.free ? free : ink;
  int get color => tool == Tool.ink
      ? colors[tool]!
      : Color(colors[tool] ?? 0xff3883c5).withValues(alpha: opacity).toARGB32();

  Map<String, dynamic> toJson() => {
    'pins': pins.map((t) => t.name).toList(),
    'tool': tool.name,
    'left': left,
    'collapsed': collapsed,
    'inkWidth': ink,
    'freeWidth': free,
    'opacity': opacity,
    for (final t in colors.keys) t.name: colors[t],
  };
}

/// First tap selects the tool; tapping an already-selected drawing tool opens
/// an anchored floating color & stroke popover directly beside the button.
class ToolButton extends StatelessWidget {
  const ToolButton(
    this.tool,
    this.tools,
    this.select, {
    this.onStyleChanged,
    this.compact = false,
    super.key,
  });

  final Tool tool;
  final Tools tools;
  final ValueChanged<Tool> select;
  final VoidCallback? onStyleChanged;
  final bool compact;

  void _handleTap(BuildContext context) {
    if (tools.tool != tool) {
      select(tool);
      return;
    }
    if (tool.draws && onStyleChanged != null) {
      final box = context.findRenderObject() as RenderBox?;
      final rect = box != null
          ? box.localToGlobal(Offset.zero) & box.size
          : const Rect.fromLTWH(120, 56, 40, 40);
      showToolStylePopover(context, rect, tools, onStyleChanged!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = tools.tool == tool;
    final label = selected && tool.draws
        ? '${context.toolName(tool)} (${context.tr("再点调色", "Tap for style")})'
        : context.toolName(tool);
    return IconButton(
      tooltip: label,
      style: IconButton.styleFrom(
        minimumSize: Size.square(compact ? 38 : 40),
        padding: EdgeInsets.zero,
        backgroundColor: selected ? Colors.white : Colors.transparent,
        shadowColor: selected ? const Color(0x1f000000) : null,
        elevation: selected ? 1 : 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: selected
              ? BorderSide(color: scheme.primary.withValues(alpha: .28))
              : BorderSide.none,
        ),
      ),
      onPressed: () => _handleTap(context),
      icon: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Icon(
            toolIcon(tool),
            size: 19,
            color: selected ? scheme.primary : const Color(0xff3c4542),
          ),
          if (tool.draws)
            Positioned(
              bottom: -5,
              child: Container(
                width: selected ? 14 : 8,
                height: 3,
                decoration: BoxDecoration(
                  color: Color(tools.colors[tool]!),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

const _palette = [
  0xffffc533,
  0xff49bd9e,
  0xff6b9bdc,
  0xffeb7281,
  0xffab72c5,
  0xff243b63,
  0xff2f3332,
];

Future<void> showToolStylePopover(
  BuildContext context,
  Rect anchor,
  Tools tools,
  VoidCallback changed,
) async {
  final screen = MediaQuery.sizeOf(context);
  const cardWidth = 268.0;
  final belowTop = anchor.bottom + 8;
  final placeBelow = belowTop + 210 <= screen.height || anchor.top < 220;
  double left;
  double? top;
  double? bottom;

  // If triggered from a side floating bar near left/right edge, open beside it.
  final fromSideBar =
      anchor.top > 100 &&
      (anchor.left < 96 || anchor.right > screen.width - 96);
  if (fromSideBar) {
    left = anchor.left < screen.width / 2
        ? anchor.right + 10
        : anchor.left - cardWidth - 10;
    top = (anchor.center.dy - 90).clamp(
      12.0,
      math.max(12.0, screen.height - 230),
    );
  } else {
    left = (anchor.center.dx - cardWidth / 2).clamp(
      12.0,
      math.max(12.0, screen.width - cardWidth - 12),
    );
    if (placeBelow) {
      top = belowTop;
    } else {
      bottom = screen.height - anchor.top + 8;
    }
  }

  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: const Color(0x08000000),
    transitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (dialogContext, _, _) {
      final t = tools.tool;
      return StatefulBuilder(
        builder: (context, update) {
          void mutate(VoidCallback action) {
            update(action);
            changed();
          }

          return Stack(
            children: [
              Positioned(
                left: left,
                top: top,
                bottom: bottom,
                width: cardWidth,
                child: Material(
                  color: const Color(0xfffcfdfb),
                  elevation: 8,
                  shadowColor: const Color(0x26000000),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: Color(0xffdfe3e0)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.toolName(t),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xff232b28),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final c in _palette)
                              GestureDetector(
                                onTap: () => mutate(() => tools.colors[t] = c),
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Color(c),
                                    border: Border.all(
                                      color: tools.colors[t] == c
                                          ? const Color(0xff1e2623)
                                          : const Color(0x22000000),
                                      width: tools.colors[t] == c ? 2.4 : 1,
                                    ),
                                  ),
                                  child: tools.colors[t] == c
                                      ? const Icon(
                                          Icons.check,
                                          size: 15,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                              ),
                          ],
                        ),
                        if (!t.snaps) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Text(
                                context.tr('粗细', 'Width'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xff5f6865),
                                ),
                              ),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context)
                                      .copyWith(trackHeight: 3),
                                  child: Slider(
                                    value: tools.width,
                                    min: t == Tool.ink ? 0.6 : 4,
                                    max: t == Tool.ink ? 6 : 32,
                                    onChanged: (v) => mutate(() {
                                      if (t == Tool.ink) {
                                        tools.ink = v;
                                      } else {
                                        tools.free = v;
                                      }
                                    }),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (t != Tool.ink) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Text(
                                context.tr('浓度', 'Opacity'),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xff5f6865),
                                ),
                              ),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context)
                                      .copyWith(trackHeight: 3),
                                  child: Slider(
                                    value: tools.opacity,
                                    min: .14,
                                    max: .65,
                                    onChanged: (v) =>
                                        mutate(() => tools.opacity = v),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

Future<void> editQuickTools(
  BuildContext context,
  Tools tools,
  VoidCallback changed,
) async {
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        void change(VoidCallback action) {
          update(action);
          changed();
        }

        return AlertDialog(
          scrollable: true,
          title: Text(context.tr('悬浮快捷栏', 'Floating quick tools')),
          content: SizedBox(
            width: 310,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('停靠在左侧', 'Dock on left side')),
                  value: tools.left,
                  onChanged: (v) => change(() => tools.left = v),
                ),
                const Divider(),
                for (final tool in [
                  ...tools.pins,
                  ...Tool.values.where((t) => !tools.pins.contains(t)),
                ])
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(context.toolName(tool)),
                    controlAffinity: ListTileControlAffinity.leading,
                    secondary: tools.pins.indexOf(tool) > 0
                        ? IconButton(
                            tooltip: context.tr('上移', 'Move up'),
                            icon: const Icon(Icons.arrow_upward, size: 18),
                            onPressed: () => change(() {
                              final i = tools.pins.indexOf(tool);
                              tools.pins.insert(i - 1, tools.pins.removeAt(i));
                            }),
                          )
                        : null,
                    value: tools.pins.contains(tool),
                    onChanged: (v) => change(() {
                      if (v == true) {
                        tools.pins.add(tool);
                      } else {
                        tools.pins.remove(tool);
                      }
                    }),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(context.tr('完成', 'Done')),
            ),
          ],
        );
      },
    ),
  );
}
