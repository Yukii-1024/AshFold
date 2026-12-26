import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../common/l10n.dart';
import '../annotation/mark.dart';
import '../annotation/tools.dart';
import 'reading_tab.dart';

/// Unified left navigation drawer switching seamlessly between PDF Outline
/// and Annotations in one cohesive panel.
class ReaderSideDrawer extends StatefulWidget {
  const ReaderSideDrawer(
    this.tab, {
    required this.showNotes,
    required this.onSelectSection,
    required this.close,
    required this.jumped,
    super.key,
  });

  final ReadingTab tab;
  final bool showNotes;
  final ValueChanged<bool> onSelectSection;
  final VoidCallback close, jumped;

  @override
  State<ReaderSideDrawer> createState() => _ReaderSideDrawerState();
}

class _ReaderSideDrawerState extends State<ReaderSideDrawer> {
  Tool? filter;

  Widget _outlineNode(PdfOutlineNode n) {
    final title = Text(
      n.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 13.5, height: 1.35),
    );
    void go() {
      widget.tab.jump(dest: n.dest);
      widget.jumped();
    }

    if (n.children.isEmpty) {
      return ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        title: title,
        onTap: n.dest == null ? null : go,
      );
    }
    return ExpansionTile(
      dense: true,
      title: GestureDetector(onTap: n.dest == null ? null : go, child: title),
      childrenPadding: const EdgeInsets.only(left: 12),
      children: n.children.map(_outlineNode).toList(),
    );
  }

  Future<void> _editComment(Mark m) async {
    var note = m.note;
    final tab = widget.tab;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('批注笔记', 'Annotation note')),
        content: TextFormField(
          initialValue: note,
          autofocus: true,
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(
            hintText: context.tr('记录想法或疑问…', 'Add your note...'),
          ),
          onChanged: (s) => note = s,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('取消', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, note),
            child: Text(context.tr('保存', 'Save')),
          ),
        ],
      ),
    );
    if (value != null && value != m.note && mounted) {
      tab.edit(Edit(removed: [m], added: [m.comment(value)]));
    }
  }

  Widget _notesList() {
    final marks =
        widget.tab.marks
            .where((m) => filter == null || filter == m.tool)
            .toList()
          ..sort((a, b) => a.page.compareTo(b.page));
    if (marks.isEmpty) {
      return Center(
        child: Text(
          context.tr('暂无批注', 'No annotations yet'),
          style: const TextStyle(color: Color(0xff727c78), fontSize: 13.5),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: marks.length,
      separatorBuilder: (_, _) => const Divider(),
      itemBuilder: (context, i) {
        final m = marks[i];
        return InkWell(
          onTap: () {
            widget.tab.jump(mark: m);
            widget.jumped();
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 6, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: Color(m.color).withAlpha(255),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'p. ${m.page}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xff5b6561),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('编辑笔记', 'Comment'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _editComment(m),
                      icon: const Icon(Icons.edit_note, size: 18),
                    ),
                    IconButton(
                      tooltip: context.tr('删除批注', 'Remove'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => widget.tab.edit(Edit(removed: [m])),
                      icon: const Icon(Icons.delete_outline, size: 18),
                    ),
                  ],
                ),
                Text(
                  m.quote.isEmpty ? context.toolName(m.tool) : m.quote,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: Color(0xff27302d),
                  ),
                ),
                if (m.note.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xfff1f4f2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      m.note,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.38,
                        color: Color(0xff3c4743),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _segmentButton(String title, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 3,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected
                  ? const Color(0xff1e2724)
                  : const Color(0xff626c68),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final outline = widget.tab.outline;
    final count = widget.tab.marks.length;
    final notesLabel = count > 0
        ? '${context.tr("批注", "Notes")} ($count)'
        : context.tr('批注', 'Notes');

    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xfffcfdfb),
        border: Border(
          right: BorderSide(color: Theme.of(context).dividerColor),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0d000000),
            blurRadius: 12,
            offset: Offset(2, 0),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: const Color(0xffecefed),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Row(
                        children: [
                          _segmentButton(
                            context.tr('目录', 'Outline'),
                            !widget.showNotes,
                            () => widget.onSelectSection(false),
                          ),
                          _segmentButton(
                            notesLabel,
                            widget.showNotes,
                            () => widget.onSelectSection(true),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (widget.showNotes)
                    PopupMenuButton<Tool>(
                      tooltip: context.tr('筛选批注', 'Filter'),
                      icon: Icon(
                        filter == null ? Icons.filter_list : toolIcon(filter!),
                        size: 19,
                      ),
                      itemBuilder: (context) => [
                        for (final t in Tool.values.where(
                          (t) => t.draws || t == Tool.read,
                        ))
                          PopupMenuItem(
                            value: t,
                            child: Text(
                              t == Tool.read
                                  ? context.tr('全部类型', 'All')
                                  : context.toolName(t),
                            ),
                          ),
                      ],
                      onSelected: (t) =>
                          setState(() => filter = t == Tool.read ? null : t),
                    ),
                  IconButton(
                    onPressed: widget.close,
                    tooltip: context.tr('收起面板', 'Close'),
                    icon: const Icon(Icons.close, size: 19),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: widget.showNotes
                  ? _notesList()
                  : outline == null
                  ? Center(
                      child: widget.tab.outlineFailed
                          ? Text(
                              context.tr('目录读取失败', 'Cannot load outline'),
                              style: const TextStyle(color: Color(0xff727c78)),
                            )
                          : const CircularProgressIndicator(),
                    )
                  : outline.isEmpty
                  ? Center(
                      child: Text(
                        context.tr('此论文没有内嵌目录', 'No embedded outline'),
                        style: const TextStyle(
                          color: Color(0xff727c78),
                          fontSize: 13.5,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      children: outline.map(_outlineNode).toList(),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
