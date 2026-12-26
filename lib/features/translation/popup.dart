import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../../common/l10n.dart';
import '../../storage/library_db.dart';
import '../reader/text_map.dart';
import 'config.dart';
import 'translator.dart';

class TranslationPopup extends StatefulWidget {
  const TranslationPopup(this.db, this.selection, this.close, {super.key});
  final LibraryDb db;
  final Passage selection;
  final VoidCallback close;
  @override
  State<TranslationPopup> createState() => _TranslationPopupState();
}

class _TranslationPopupState extends State<TranslationPopup> {
  final token = CancelToken();
  Failure? failure;
  Translation? result;
  bool missing = false;
  @override
  void initState() {
    super.initState();
    lookup();
  }

  @override
  void dispose() {
    token.cancel();
    super.dispose();
  }

  Future<void> lookup() async {
    try {
      final translator = await Translator.load(widget.db);
      if (!mounted) return;
      if (translator == null) {
        setState(() => missing = true);
        return;
      }
      final answer = await translator.translate(widget.selection, token);
      if (mounted) setState(() => result = answer);
    } on Failure catch (e) {
      if (mounted) setState(() => failure = e);
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    elevation: 3,
    borderRadius: BorderRadius.circular(8),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 6, 12),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    widget.selection.text,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                if (result?.ipa.isNotEmpty ?? false) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      result!.ipa,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xff6a746f),
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                IconButton(
                  tooltip: context.tr('关闭', 'Close'),
                  onPressed: widget.close,
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
            if (result != null)
              _ResultBody(result!)
            else if (missing || failure != null) ...[
              Text(
                missing
                    ? context.tr('未配置翻译服务', 'Translation is not configured')
                    : failureText(context, failure!),
              ),
              if (missing || failure == Failure.config)
                TextButton(
                  onPressed: () async {
                    await configure(context, widget.db);
                    if (mounted) widget.close();
                  },
                  child: Text(context.tr('配置', 'Configure')),
                ),
            ] else
              const LinearProgressIndicator(),
          ],
        ),
      ),
    ),
  );
}

class _ResultBody extends StatelessWidget {
  const _ResultBody(this.result);
  final Translation result;

  @override
  Widget build(BuildContext context) {
    final hasBasic = result.partOfSpeech.isNotEmpty || result.basic.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasBasic)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (result.partOfSpeech.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(right: 8, top: 1),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xffe7eeeb),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      result.partOfSpeech,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xff3c5a52),
                      ),
                    ),
                  ),
                Expanded(
                  child: SelectableText(
                    result.basic,
                    style: const TextStyle(fontSize: 14, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        if (result.contextual.isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xfff2f5f3),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('\u8bed\u5883', 'In context'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xff7a847f),
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  result.contextual,
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
