import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import '../common/l10n.dart';
import '../storage/library_db.dart';
import 'theme.dart';
import 'workspace.dart';

final libraryBootstrapProvider = FutureProvider((ref) async {
  await pdfrxFlutterInitialize();
  final root = await getApplicationSupportDirectory();
  await root.create(recursive: true);
  final db = LibraryDb(root);
  ref.onDispose(db.close);
  return (db: db, settings: await db.settings(), papers: await db.recent());
});

class AshfoldApp extends ConsumerStatefulWidget {
  const AshfoldApp({super.key, this.files = const []});
  final List<String> files;

  @override
  ConsumerState<AshfoldApp> createState() => _AshfoldAppState();
}

class _AshfoldAppState extends ConsumerState<AshfoldApp> {
  String? language;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(libraryBootstrapProvider);
    final code = language ?? state.value?.settings['locale'];
    return MaterialApp(
      title: '灰折',
      debugShowCheckedModeBanner: false,
      locale: code == null ? null : Locale(code),
      supportedLocales: const [Locale('en'), Locale('zh')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildAshfoldTheme(),
      home: state.when(
        data: (data) => Workspace(
          db: data.db,
          settings: data.settings,
          papers: data.papers,
          files: widget.files,
          setLanguage: (l) => setState(() => language = l),
        ),
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (_, _) => Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.tr(
                      '无法初始化 PDF 引擎或本地数据库，请检查存储空间和权限。',
                      'Cannot open PDF engine or database. Check storage and permissions.',
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(libraryBootstrapProvider),
                    child: Text(context.tr('重试', 'Retry')),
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
