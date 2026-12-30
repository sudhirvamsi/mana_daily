import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../shared/services/app_services.dart';
import '../../shared/services/backup_service.dart';
import '../../shared/services/share_service.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});
  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  List<(File, DateTime)>? _local;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final files = await context.read<BackupService>().localBackups();
    final list = [for (final f in files) (f, await f.lastModified())];
    if (mounted) setState(() => _local = list);
  }

  /// Runs one action at a time and reports failures in plain words.
  Future<void> _run(Future<String?> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    String? message;
    try {
      message = await action();
    } on BackupException catch (e) {
      if (mounted) message = context.t(e.message);
    } catch (e, s) {
      debugPrint('Backup action failed: $e\n$s');
      if (mounted) message = context.t('Something went wrong. Please try again.');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (message != null) showSnack(context, message);
    await _refresh();
  }

  String get _fileName => 'maviq_backup_${dateKey(DateTime.now())}.json';

  Future<bool> _warn() => confirm(
    context,
    title: context.t('Before you continue'),
    message: context.t('This file is not encrypted. Anyone who opens it can read your notes, money and health data. Keep it somewhere safe. Full account and card numbers are not in it.'),
    action: context.t('Continue'),
    destructive: false,
  );

  Future<String?> _restore(Uint8List bytes) async {
    final services = context.read<AppServices>();
    final info = services.backup.inspect(bytes);
    final done = context.t('Your data has been restored.');
    final ok = await confirm(
      context,
      title: context.t('Replace all data?'),
      message: context.t('Everything in the app now will be replaced by the backup from {date} ({n} records). A safety copy of your current data is saved first.', {
        'date': context.l10n.dateTime(info.createdAt),
        'n': info.records,
      }),
      action: context.t('Restore'),
    );
    if (!ok) return null;
    await services.backup.restore(bytes);
    await services.reloadAfterRestore();
    return done;
  }

  @override
  Widget build(BuildContext context) {
    final backup = context.read<BackupService>();
    final share = context.read<ShareService>();
    Widget action(IconData icon, String title, String subtitle, Future<String?> Function() run) =>
        ListTile(enabled: !_busy, leading: Icon(icon), title: Text(context.t(title)), subtitle: Text(context.t(subtitle)), onTap: () => _run(run));
    return AppPage(
      title: context.t('Backup and restore'),
      body: ListView(
        padding: pagePadding,
        children: [
          if (_busy) const Padding(padding: EdgeInsets.only(bottom: 12), child: LinearProgressIndicator()),
          NoticeCard(context.t('Your data exists only on this phone. If the phone is lost or the app is removed, only a backup file you saved elsewhere can bring it back.')),
          SectionTitle(context.t('Backup')),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                action(Icons.save_alt_rounded, 'Save backup file', 'Choose a folder on this phone', () async {
                  final saved = context.t('Backup saved');
                  if (!await _warn()) return null;
                  final uri = await FilePicker.saveFile(fileName: _fileName, bytes: await backup.create(), mimeType: 'application/json');
                  return uri == null ? null : saved;
                }),
                action(Icons.ios_share_rounded, 'Share backup file', 'Send it to another app or phone', () async {
                  if (!await _warn()) return null;
                  await share.shareFiles({_fileName: await backup.create()}, 'application/json');
                  return null;
                }),
                action(Icons.history_rounded, 'Quick copy inside the app', 'Useful before big changes. Removed if the app is uninstalled.', () async {
                  final saved = context.t('Backup saved');
                  await backup.saveLocal();
                  return saved;
                }),
              ],
            ),
          ),
          SectionTitle(context.t('Restore')),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                action(Icons.folder_open_rounded, 'Restore from a file', 'Choose a MAVIQ backup file', () async {
                  final file = await FilePicker.pickFile();
                  return file == null || !mounted ? null : _restore(await file.readAsBytes());
                }),
                for (final (f, at) in _local ?? const <(File, DateTime)>[])
                  ListTile(
                    enabled: !_busy,
                    leading: const Icon(Icons.description_outlined),
                    title: Text(context.l10n.dateTime(at)),
                    subtitle: Text(context.t(p.basename(f.path).startsWith('before_restore') ? 'Safety copy made before a restore' : 'Quick copy')),
                    trailing: IconButton(
                      tooltip: context.t('Delete'),
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () async {
                        await confirmDelete(context, context.l10n.dateTime(at), () async => f.delete());
                        await _refresh();
                      },
                    ),
                    onTap: () => _run(() async => _restore(await f.readAsBytes())),
                  ),
              ],
            ),
          ),
          SectionTitle(context.t('Export')),
          AppCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: action(Icons.table_chart_outlined, 'Export to spreadsheet files', 'CSV files that open in Excel or Google Sheets', () async {
              final empty = context.t('There is no data to export yet.');
              final files = await backup.exportCsv();
              if (files.isEmpty) return empty;
              if (!mounted || !await _warn()) return null;
              await share.shareFiles(files, 'text/csv');
              return null;
            }),
          ),
        ],
      ),
    );
  }
}
