import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../common/l10n.dart';
import '../../storage/library_db.dart';
import '../reader/page_space.dart';
import 'cover_cache.dart';

class RecentPapersView extends StatelessWidget {
  const RecentPapersView({
    super.key,
    required this.papers,
    required this.covers,
    required this.busy,
    required this.positionOf,
    required this.onImport,
    required this.onOpen,
    required this.onRename,
  });

  final List<Paper> papers;
  final CoverCache covers;
  final bool busy;
  final Bookmark Function(Paper paper) positionOf;
  final VoidCallback onImport;
  final ValueChanged<Paper> onOpen;
  final ValueChanged<Paper> onRename;

  static int _columnsForWidth(double width) {
    if (width >= 1420) return 6;
    if (width >= 1040) return 5;
    if (width >= 720) return 4;
    if (width >= 480) return 3;
    return 2;
  }

  @override
  Widget build(BuildContext context) {
    if (papers.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xffe9eeeb),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.library_books_outlined,
                  size: 30,
                  color: Color(0xff4a5954),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                context.tr('书架暂无文献', 'Your bookshelf is empty'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Color(0xff222a27),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                context.tr(
                  '从设备导入本地 PDF 论文开始阅读与手写批注',
                  'Import local PDF papers to start reading and annotating',
                ),
                style: const TextStyle(
                  fontSize: 13.5,
                  color: Color(0xff68726e),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: busy ? null : onImport,
                icon: const Icon(Icons.add, size: 19),
                label: Text(context.tr('导入 PDF', 'Import PDF')),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        final cols = _columnsForWidth(totalWidth);
        final horizontalPad = totalWidth >= 720 ? 32.0 : 20.0;
        final crossSpacing = totalWidth >= 1040 ? 28.0 : 22.0;
        final avail = math.max(
          120.0,
          totalWidth - horizontalPad * 2 - crossSpacing * (cols - 1),
        );
        final cardWidth = avail / cols;
        // Exact Letter/A4 academic paper proportion (1 : 1.35) plus fixed
        // 2-line title slot so covers never stretch vertically in portrait.
        final coverHeight = cardWidth * 1.35;
        const titleSlotHeight = 48.0;

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                24,
                horizontalPad,
                36,
              ),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 26,
                  crossAxisSpacing: crossSpacing,
                  mainAxisExtent: coverHeight + titleSlotHeight,
                ),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final paper = papers[index];
                  final bookmark = positionOf(paper);
                  return _PaperBookCard(
                    key: ValueKey(paper.id),
                    paper: paper,
                    covers: covers,
                    coverHeight: coverHeight,
                    page: bookmark.page,
                    enabled: !busy,
                    onTap: () => onOpen(paper),
                    onRename: () => onRename(paper),
                  );
                }, childCount: papers.length),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PaperBookCard extends StatefulWidget {
  const _PaperBookCard({
    super.key,
    required this.paper,
    required this.covers,
    required this.coverHeight,
    required this.page,
    required this.enabled,
    required this.onTap,
    required this.onRename,
  });

  final Paper paper;
  final CoverCache covers;
  final double coverHeight;
  final int page;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback onRename;

  @override
  State<_PaperBookCard> createState() => _PaperBookCardState();
}

class _PaperBookCardState extends State<_PaperBookCard> {
  File? cover;

  @override
  void initState() {
    super.initState();
    cover = widget.covers.peek(widget.paper.id);
    if (cover == null) _load();
  }

  @override
  void didUpdateWidget(_PaperBookCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paper.id != widget.paper.id) {
      cover = widget.covers.peek(widget.paper.id);
      if (cover == null) _load();
    }
  }

  Future<void> _load() async {
    final file = await widget.covers.get(widget.paper.id);
    if (mounted && file != null) {
      setState(() => cover = file);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.paper.pages;
    final progress = total <= 1
        ? (widget.page >= 1 ? 1.0 : 0.0)
        : (widget.page / total).clamp(0.0, 1.0);

    return GestureDetector(
      onTap: widget.enabled ? widget.onTap : null,
      onLongPress: widget.enabled ? widget.onRename : null,
      onSecondaryTap: widget.enabled ? widget.onRename : null,
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: widget.coverHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(3),
                  bottomLeft: Radius.circular(3),
                  topRight: Radius.circular(7),
                  bottomRight: Radius.circular(7),
                ),
                border: Border.all(color: const Color(0xffd7dcd8)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1218221e),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(2.5),
                  bottomLeft: Radius.circular(2.5),
                  topRight: Radius.circular(6.5),
                  bottomRight: Radius.circular(6.5),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (cover != null)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(5, 3, 3, 3),
                        child: Image.file(
                          cover!,
                          fit: BoxFit.contain,
                          alignment: Alignment.center,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, _, _) => _fallbackCover(),
                        ),
                      )
                    else
                      _fallbackCover(),
                    const Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: 5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Color(0x0c000000),
                          border: Border(
                            right: BorderSide(
                              color: Color(0x12000000),
                              width: 0.8,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 7,
                      bottom: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xeef6f7f5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: const Color(0xffdcdfdd),
                            width: 0.8,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          child: Text(
                            '${widget.page} / $total',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: Color(0xff47524e),
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (widget.page > 1)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 2.5,
                          backgroundColor: const Color(0x18000000),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 9),
          Expanded(
            child: Text(
              widget.paper.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                height: 1.32,
                color: Color(0xff1e2623),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fallbackCover() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 14, 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(width: 28, height: 2.5, color: const Color(0xff355c53)),
        const SizedBox(height: 10),
        Text(
          widget.paper.title,
          maxLines: 4,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            height: 1.35,
            color: Color(0xff2c3633),
          ),
        ),
        const Spacer(),
        const Text(
          'PDF',
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w600,
            color: Color(0xff8a9490),
          ),
        ),
      ],
    ),
  );
}
