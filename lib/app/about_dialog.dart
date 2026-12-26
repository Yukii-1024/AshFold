import 'package:material_ui/material_ui.dart';

import '../common/l10n.dart';

Future<void> showAshfoldAboutDialog(BuildContext context) async {
  final openLicenses = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.asset(
              'assets/branding/icon.png',
              width: 40,
              height: 40,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '灰折',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
                Text(
                  'v0.1.0',
                  style: TextStyle(fontSize: 12, color: Color(0xff6b7470)),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              dialogContext.tr(
                '本地优先的个人科研论文阅读、手写批注与划词翻译工具。',
                'A local-first research paper reader with stylus annotation and contextual translation.',
              ),
              style: const TextStyle(height: 1.45),
            ),
            const SizedBox(height: 10),
            Text(
              dialogContext.tr(
                '所有导入的 PDF 副本、阅读进度与手写标注均独立保存在本地设备中，不修改原始文件。',
                'All managed PDF copies, reading progress, and annotations are stored locally without modifying original files.',
              ),
              style: const TextStyle(
                fontSize: 13,
                height: 1.45,
                color: Color(0xff5b6460),
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.description_outlined, size: 18),
              label: Text(dialogContext.tr('查看开源许可', 'Open-Source Licenses')),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(dialogContext.tr('关闭', 'Close')),
        ),
      ],
    ),
  );
  if (openLicenses == true && context.mounted) {
    showLicensePage(
      context: context,
      applicationName: '灰折',
      applicationVersion: '0.1.0',
    );
  }
}
