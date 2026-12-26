import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../common/l10n.dart';
import '../features/annotation/mark.dart';
import '../features/annotation/tools.dart';
import '../features/library/cover_cache.dart';
import '../features/library/import.dart';
import '../features/library/pdf_picker.dart';
import '../features/library/recent_page.dart';
import '../features/reader/pane.dart';
import '../features/reader/panels.dart';
import '../features/reader/reading_tab.dart';
import '../features/reader/toolbar.dart';
import '../features/translation/config.dart';
import '../storage/library_db.dart';
import 'about_dialog.dart';

class Workspace extends StatefulWidget {
  const Workspace({
    super.key,
    required this.db,
    required this.settings,
    required this.papers,
    required this.files,
    required this.setLanguage,
  });

  final LibraryDb db;
  final List<Paper> papers;
  final Map<String, dynamic> settings;
  final List<String> files;
  final ValueChanged<String> setLanguage;

  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> with WidgetsBindingObserver {
  final tabs = <ReadingTab>[];
  final budget = PdfImageCacheBudget(maximumBytes: 96 * 1024 * 1024);
  late final covers = CoverCache(widget.db);
  late final tools = Tools(widget.settings['tools'] ?? {});
  late List<Paper> papers = widget.papers;
  ReadingTab? left, right, active;
  bool library = true, showDrawer = false, drawerNotes = false, busy = true;
  double ratio = .5;
  Timer? toolTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) restore();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    flush();
    for (final t in tabs) {
      t.dispose();
    }
    budget.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) flush();
  }

  @override
  void didHaveMemoryPressure() {
    left?.viewer?.releaseCachedResources();
    right?.viewer?.releaseCachedResources();
    budget.clear();
  }

  void syncPaper(ReadingTab t) {
    for (final (i, p) in papers.indexed) {
      if (p.id == t.paper.id) {
        papers[i] = Paper(p.id, p.title, p.pages, t.position);
      }
    }
  }

  void flush() {
    for (final t in tabs) {
      t.flush();
      syncPaper(t);
    }
    if (toolTimer != null) saveTools();
  }

  void failed() {
    if (mounted) {
      context.message(
        context.tr(
          '本地数据库操作失败，请检查存储空间并重试',
          'Database failed. Check storage and retry.',
        ),
      );
    }
  }

  void save(String key, Object value) {
    widget.db.set(key, value).catchError((Object e) => failed());
  }

  void session() {
    save('tabs', {
      'ids': tabs.map((t) => t.paper.id).toList(),
      'left': left?.paper.id,
      'right': right?.paper.id,
      'active': active?.paper.id,
      'library': library,
      'ratio': ratio,
    });
  }

  void saveTools() {
    toolTimer?.cancel();
    toolTimer = null;
    save('tools', tools);
  }

  void changed() {
    setState(() {});
    toolTimer?.cancel();
    toolTimer = Timer(const Duration(milliseconds: 180), saveTools);
  }

  void select(Tool t) {
    tools.tool = t;
    changed();
  }

  ReadingTab? find(String? id) =>
      tabs.where((t) => t.paper.id == id).firstOrNull;

  Future<ReadingTab> createTab(Paper p) async {
    final marks = await widget.db.marks(p.id);
    final tab = ReadingTab(widget.db, p, marks, failed);
    tabs.add(tab);
    return tab;
  }

  Future<void> restore() async {
    final data = widget.settings['tabs'];
    try {
      if (data != null) {
        for (final id in data['ids']) {
          final paper = papers.where((p) => p.id == id).firstOrNull;
          if (paper != null && find(id) == null) await createTab(paper);
        }
        left = find(data['left']) ?? tabs.firstOrNull;
        right = find(data['right']);
        if (left == right) right = null;
        active = right != null && find(data['active']) == right ? right : left;
        ratio = ((data['ratio'] as num?)?.toDouble() ?? .5).clamp(.26, .74);
        library = left == null || data['library'] == true;
      }
    } catch (_) {
      failed();
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (widget.files.isNotEmpty) {
      await pick(widget.files.map(XFile.new).toList());
    }
  }

  Future<void> pick([List<XFile>? initial]) async {
    if (busy) return;
    setState(() => busy = true);
    Future<void> Function()? cleanup;
    try {
      final picked = await pickPdfFiles(initial);
      cleanup = picked.dispose;
      for (final file in picked.files) {
        if (!mounted) return;
        try {
          final result = await importPdf(widget.db, file);
          if (!mounted) return;
          if (result.duplicate) {
            context.message(context.tr('此论文已在库中', 'Already in library'));
          }
          await open(result.paper);
        } on PdfPasswordException {
          if (mounted) {
            context.message(
              context.tr('暂不支持加密 PDF', 'Password-protected PDF is unsupported'),
            );
          }
        } on PdfException {
          if (mounted) {
            context.message(
              context.tr('PDF 已损坏或无法解析', 'Invalid or unreadable PDF'),
            );
          }
        } on FormatException {
          if (mounted) context.message(context.tr('PDF 没有页面', 'Empty PDF'));
        } on FileSystemException catch (e) {
          if (mounted) fileError(e);
        } catch (_) {
          failed();
        }
      }
    } catch (_) {
      if (mounted) {
        context.message(
          context.tr(
            '无法选择文件，请检查访问权限',
            'Unable to select files. Check permissions.',
          ),
        );
      }
    } finally {
      if (cleanup != null) await cleanup();
      if (mounted) setState(() => busy = false);
    }
  }

  void fileError(FileSystemException e) {
    context.message(switch (e.osError?.errorCode) {
      2 => context.tr('文件不存在，请重新导入', 'Missing file. Reimport the original.'),
      13 => context.tr('无权读取文件', 'File access denied'),
      _ => context.tr('文件读写失败，请检查存储空间', 'File error. Check available storage'),
    });
  }

  Future<void> open(Paper paper) async {
    try {
      if (!await widget.db.file(paper.id).exists()) {
        if (mounted) {
          context.message(
            context.tr(
              '托管副本不存在，请重新导入',
              'Managed file missing. Reimport the original.',
            ),
          );
        }
        return;
      }
      await widget.db.touch(paper.id);
      papers = await widget.db.recent();
      final current = papers.firstWhere((p) => p.id == paper.id);
      final tab = find(current.id) ?? await createTab(current);
      if (mounted) activateTab(tab);
    } catch (_) {
      failed();
    }
  }

  void activateTab(ReadingTab t) {
    flush();
    setState(() {
      library = false;
      if (t != left && t != right) {
        left = t;
        right = null;
      }
      active = t;
    });
    session();
  }

  void close(ReadingTab t) {
    syncPaper(t);
    setState(() {
      tabs.remove(t);
      if (t == left || t == right) {
        left = t == left ? right ?? tabs.lastOrNull : left;
        active = left;
        right = null;
      }
      if (tabs.isEmpty) library = true;
    });
    t.dispose();
    session();
  }

  void unsplit() {
    setState(() {
      right = null;
      active = left;
    });
    session();
  }

  Future<void> rename(Paper paper) async {
    var draft = paper.title;
    final form = GlobalKey<FormState>();
    final nextTitle = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        void submit() {
          if (form.currentState!.validate()) {
            Navigator.pop(dialogContext, draft.trim());
          }
        }

        return AlertDialog(
          title: Text(dialogContext.tr('重命名论文', 'Rename paper')),
          content: SizedBox(
            width: 340,
            child: Form(
              key: form,
              child: TextFormField(
                autofocus: true,
                initialValue: draft,
                selectAllOnFocus: true,
                onChanged: (v) => draft = v,
                onFieldSubmitted: (_) => submit(),
                validator: (v) {
                  final trimmed = (v ?? '').trim();
                  if (trimmed.isEmpty) {
                    return dialogContext.tr('名称不能为空', 'Name cannot be empty');
                  }
                  if (papers.any(
                    (p) => p.id != paper.id && p.title == trimmed,
                  )) {
                    return dialogContext.tr(
                      '已存在同名论文',
                      'A paper with this name already exists',
                    );
                  }
                  return null;
                },
                decoration: InputDecoration(
                  hintText: dialogContext.tr('输入论文显示名称', 'Display name'),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(dialogContext.tr('取消', 'Cancel')),
            ),
            FilledButton(
              onPressed: submit,
              child: Text(dialogContext.tr('保存', 'Save')),
            ),
          ],
        );
      },
    );
    if (nextTitle == null || nextTitle == paper.title || !mounted) return;
    try {
      await widget.db.renamePaper(paper.id, nextTitle);
      if (!mounted) return;
      setState(() {
        for (final (i, p) in papers.indexed) {
          if (p.id == paper.id) {
            papers[i] = Paper(p.id, nextTitle, p.pages, p.position);
          }
        }
        find(paper.id)?.rename(nextTitle);
      });
    } catch (_) {
      failed();
    }
  }

  Future<void> splitMenu(ReadingTab t, Offset at) async {
    if (t == active || active == null || library) return;
    final choice = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromSize(
        Rect.fromLTWH(at.dx, at.dy, 1, 1),
        MediaQuery.sizeOf(context),
      ),
      items: [
        PopupMenuItem(
          value: true,
          child: Text(context.tr('分屏阅读', 'Split view')),
        ),
      ],
    );
    if (choice == true && mounted && t != active && tabs.contains(t)) {
      setState(() {
        left = active;
        right = t;
        ratio = .5;
      });
      session();
    }
  }

  Widget _moreMenu() {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    return PopupMenuButton<String>(
      tooltip: context.tr('更多', 'More'),
      icon: const Icon(Icons.more_vert, size: 20),
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'api',
          child: Text(context.tr('翻译服务', 'Translation service')),
        ),
        PopupMenuItem(value: 'language', child: Text(zh ? 'English' : '简体中文')),
        PopupMenuItem(value: 'about', child: Text(context.tr('关于', 'About'))),
      ],
      onSelected: (value) {
        switch (value) {
          case 'language':
            final lang = zh ? 'en' : 'zh';
            widget.setLanguage(lang);
            save('locale', lang);
          case 'api':
            configure(context, widget.db);
          case 'about':
            showAshfoldAboutDialog(context);
        }
      },
    );
  }

  Widget _tabPills() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final t in tabs)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: GestureDetector(
                onLongPressStart: (e) => splitMenu(t, e.globalPosition),
                onSecondaryTapDown: (e) => splitMenu(t, e.globalPosition),
                child: Material(
                  color: !library && t == active
                      ? Colors.white
                      : const Color(0xffeaeceb),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: !library && t == active
                          ? const Color(0xffcad4d0)
                          : Colors.transparent,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => activateTab(t),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 11, right: 4),
                      child: SizedBox(
                        height: 36,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 165),
                              child: Text(
                                t.paper.title,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: !library && t == active
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: !library && t == active
                                      ? const Color(0xff1e2724)
                                      : const Color(0xff59625f),
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            SizedBox(
                              width: 28,
                              height: 28,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                tooltip: context.tr('关闭标签', 'Close tab'),
                                icon: const Icon(Icons.close, size: 15),
                                onPressed: () => close(t),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _libraryHeader() {
    return Container(
      height: 56,
      color: const Color(0xfffcfdfb),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: Image.asset(
              'assets/branding/icon.png',
              width: 28,
              height: 28,
            ),
          ),
          const SizedBox(width: 10),
          const Text(
            '灰折',
            style: TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
              color: Color(0xff1c2421),
            ),
          ),
          if (papers.isNotEmpty) ...[
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xffedf0ee),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${papers.length}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xff5b6460),
                ),
              ),
            ),
          ],
          const SizedBox(width: 16),
          if (tabs.isNotEmpty) Expanded(child: _tabPills()) else const Spacer(),
          const SizedBox(width: 10),
          FilledButton.tonalIcon(
            onPressed: busy ? null : () => pick(),
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.tr('导入 PDF', 'Import PDF')),
          ),
          const SizedBox(width: 4),
          _moreMenu(),
        ],
      ),
    );
  }

  Widget _readerHeader(ReadingTab tab) {
    return Container(
      height: 52,
      color: const Color(0xfffcfdfb),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Row(
        children: [
          readerIconButton(
            context,
            Icons.grid_view_rounded,
            context.tr('返回书架', 'Bookshelf'),
            () {
              flush();
              setState(() => library = true);
              session();
            },
          ),
          readerIconButton(
            context,
            Icons.view_sidebar_outlined,
            context.tr('目录与批注', 'Outline & Notes'),
            () => setState(() => showDrawer = !showDrawer),
            active: showDrawer,
          ),
          const SizedBox(width: 6),
          Expanded(child: _tabPills()),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: math.max(180, MediaQuery.sizeOf(context).width - 250),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ReaderToolCapsule(
                tab: tab,
                tools: tools,
                onSelectTool: select,
                onToolsChanged: changed,
              ),
            ),
          ),
          if (right != null)
            readerIconButton(
              context,
              Icons.close_fullscreen,
              context.tr('退出分屏', 'End split'),
              unsplit,
            ),
          _moreMenu(),
        ],
      ),
    );
  }

  Widget pane(ReadingTab t) => Listener(
    key: ObjectKey(t),
    onPointerDown: (_) {
      if (t != active) activateTab(t);
    },
    child: ReaderPane(t, tools, budget),
  );

  Widget split() => LayoutBuilder(
    builder: (context, box) {
      final divider = Platform.isAndroid ? 44.0 : 22.0;
      final w = math.max(1.0, box.maxWidth - divider);
      return Row(
        children: [
          SizedBox(
            width: right == null ? box.maxWidth : w * ratio,
            child: pane(left!),
          ),
          if (right != null) ...[
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: unsplit,
              onSecondaryTap: unsplit,
              onHorizontalDragUpdate: (d) => setState(
                () => ratio = (ratio + d.delta.dx / w).clamp(.26, .74),
              ),
              onHorizontalDragEnd: (_) => session(),
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: SizedBox(
                  width: divider,
                  child: const Center(
                    child: Icon(
                      Icons.drag_indicator,
                      size: 18,
                      color: Color(0xff727b77),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(child: pane(right!)),
          ],
        ],
      );
    },
  );

  Widget reader(ReadingTab tab) => LayoutBuilder(
    builder: (context, box) {
      final compact = box.maxWidth < (right == null ? 920 : 1220);
      Widget drawer() {
        void closeDrawer() => setState(() => showDrawer = false);
        return SizedBox(
          width: math.min(box.maxWidth * .82, 286),
          child: ReaderSideDrawer(
            tab,
            showNotes: drawerNotes,
            onSelectSection: (notes) => setState(() => drawerNotes = notes),
            close: closeDrawer,
            jumped: () {
              if (compact) closeDrawer();
            },
          ),
        );
      }

      return Stack(
        children: [
          Row(
            children: [
              if (showDrawer && !compact) drawer(),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(child: split()),
                    QuickToolsBar(
                      tools: tools,
                      onSelectTool: select,
                      onToolsChanged: changed,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (compact && showDrawer)
            Align(alignment: Alignment.centerLeft, child: drawer()),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final tab = active;
    if (library || tab == null) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _libraryHeader(),
              const Divider(),
              if (busy) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: RecentPapersView(
                  papers: papers,
                  covers: covers,
                  busy: busy,
                  positionOf: (p) => find(p.id)?.position ?? p.position,
                  onImport: () => pick(),
                  onOpen: (p) async {
                    setState(() => busy = true);
                    await open(p);
                    if (mounted) setState(() => busy = false);
                  },
                  onRename: rename,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: tab,
          builder: (context, child) => PopScope(
            canPop: false,
            onPopInvokedWithResult: (popped, result) {
              if (popped) return;
              if (tab.history.isNotEmpty) {
                tab.back();
              } else if (right != null) {
                unsplit();
              } else {
                flush();
                setState(() => library = true);
                session();
              }
            },
            child: Column(
              children: [
                _readerHeader(tab),
                const Divider(),
                if (busy) const LinearProgressIndicator(minHeight: 2),
                Expanded(child: reader(tab)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
