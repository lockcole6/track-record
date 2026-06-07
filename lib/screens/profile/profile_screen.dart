import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/csv_service.dart';
import '../../core/file_export.dart';
import '../../core/local_storage.dart';
import '../../core/supabase_client.dart';
import '../../models/profile.dart';
import '../../models/time_record.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Profile? _profile;
  Map<String, int> _stats = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    if (AppStorage.isLocalMode) {
      final records = AppStorage.getRecords();
      final counts = <String, int>{};
      for (final r in records) {
        counts[r.event] = (counts[r.event] ?? 0) + 1;
      }
      setState(() {
        _stats = {'total': records.length, ...counts};
        _isLoading = false;
      });
      return;
    }
    final user = supabase.auth.currentUser;
    if (user == null) { if (mounted) context.go('/auth'); return; }
    try {
      final userId = user.id;
      final profileData = await supabase.from('profiles').select().eq('id', userId).maybeSingle();
      final countData = await supabase.from('time_records').select().eq('user_id', userId);
      final records = countData as List;
      final statsByEvent = <String, int>{};
      for (final r in records) {
        final event = r['event'] as String;
        statsByEvent[event] = (statsByEvent[event] ?? 0) + 1;
      }
      setState(() {
        _profile = profileData != null ? Profile.fromJson(profileData) : null;
        _stats = {'total': records.length, ...statsByEvent};
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _editName() async {
    final controller = TextEditingController(text: AppStorage.displayName);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C28),
        title: const Text('名前を変更'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: '表示名'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('キャンセル')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty) {
      await AppStorage.setDisplayName(result);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayName = AppStorage.isLocalMode ? AppStorage.displayName : (_profile?.displayName ?? '未設定');

    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildProfileCard(displayName),
                  const SizedBox(height: 20),
                  _buildStats(),
                  const SizedBox(height: 20),
                  _buildActions(context),
                ],
              ),
            ),
    );
  }

  Widget _buildProfileCard(String displayName) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 36,
            backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
            child: Text(
              displayName[0].toUpperCase(),
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(displayName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              if (AppStorage.isLocalMode) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _editName,
                  child: Icon(Icons.edit_outlined, size: 16, color: Theme.of(context).colorScheme.primary),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            AppStorage.isLocalMode ? 'ローカルモード' : (supabase.auth.currentUser?.email ?? ''),
            style: const TextStyle(fontSize: 13, color: Color(0xFF8888AA)),
          ),
        ],
      ),
    );
  }

  Widget _buildStats() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('記録統計', style: TextStyle(fontSize: 13, color: Color(0xFF8888AA), fontWeight: FontWeight.w600, letterSpacing: 1)),
          const SizedBox(height: 16),
          Row(
            children: [
              _statItem('合計記録数', '${_stats['total'] ?? 0}回'),
              _statItem('100m', '${_stats['100m'] ?? 0}回'),
              _statItem('200m', '${_stats['200m'] ?? 0}回'),
              _statItem('400m', '${_stats['400m'] ?? 0}回'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statItem(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 10, color: Color(0xFF8888AA))),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAll(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C28),
        title: const Text('記録を全削除'),
        content: const Text('すべての記録を削除します。\nこの操作は取り消せません。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('全削除', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    if (AppStorage.isLocalMode) {
      for (final r in AppStorage.getRecords()) {
        await AppStorage.deleteRecord(r.id);
      }
    } else {
      final deleteUser = supabase.auth.currentUser;
      if (deleteUser == null) { if (context.mounted) context.go('/auth'); return; }
      await supabase.from('time_records').delete().eq('user_id', deleteUser.id);
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('すべての記録を削除しました')),
      );
      _load();
    }
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C28),
        title: const Text('アカウントを削除'),
        content: const Text(
          'アカウントとすべての記録を削除します。\nこの操作は取り消せません。',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('削除する', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final user = supabase.auth.currentUser;
    if (user == null) { if (context.mounted) context.go('/auth'); return; }

    try {
      await supabase.from('time_records').delete().eq('user_id', user.id);
      await supabase.from('profiles').delete().eq('id', user.id);
      await supabase.rpc('delete_user');
      await supabase.auth.signOut();
      await AppStorage.clearMode();
      if (context.mounted) context.go('/welcome');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('削除に失敗しました: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  Future<void> _exportAllCsv(BuildContext context) async {
    try {
      List<TimeRecord> records;
      if (AppStorage.isLocalMode) {
        records = AppStorage.getRecords();
      } else {
        final user = supabase.auth.currentUser;
        if (user == null) { if (context.mounted) context.go('/auth'); return; }
        final data = await supabase
            .from('time_records')
            .select()
            .eq('user_id', user.id)
            .order('recorded_at', ascending: false);
        records = (data as List).map((e) => TimeRecord.fromJson(e)).toList();
      }
      if (records.isEmpty) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('エクスポートする記録がありません')),
          );
        }
        return;
      }
      final filename = 'track_record_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv';
      if (kIsWeb && context.mounted) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('CSVをダウンロード'),
            content: Text('${records.length}件の記録を\n$filename としてダウンロードします。'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('キャンセル')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ダウンロード')),
            ],
          ),
        );
        if (confirmed != true) return;
      }
      final csv = CsvService.exportToCsv(records);
      await saveCsvFile(csv, filename);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('エクスポートに失敗しました: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  Widget _buildActions(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.table_chart_outlined, color: Theme.of(context).colorScheme.primary),
            title: const Text('CSVをインポート'),
            subtitle: const Text('CSVファイルから記録を取り込む（列マッピング対応）', style: TextStyle(fontSize: 11)),
            trailing: const Icon(Icons.chevron_right, color: Color(0xFF8888AA)),
            onTap: () => context.push('/csv-import').then((_) => _load()),
          ),
          const Divider(height: 1, indent: 16),
          ListTile(
            leading: Icon(Icons.download_outlined, color: Theme.of(context).colorScheme.primary),
            title: const Text('CSVをエクスポート'),
            subtitle: const Text('すべての記録をCSVファイルに保存', style: TextStyle(fontSize: 11)),
            trailing: const Icon(Icons.chevron_right, color: Color(0xFF8888AA)),
            onTap: () => _exportAllCsv(context),
          ),
          const Divider(height: 1, indent: 16),
          ListTile(
            leading: Icon(Icons.upload_file_outlined, color: Theme.of(context).colorScheme.primary),
            title: const Text('JAAFデータをインポート'),
            subtitle: const Text('マイページからコピーした記録を一括インポート', style: TextStyle(fontSize: 11)),
            trailing: const Icon(Icons.chevron_right, color: Color(0xFF8888AA)),
            onTap: () => context.push('/import'),
          ),
          const Divider(height: 1, indent: 16),
          if (AppStorage.isLocalMode) ...[
            ListTile(
              leading: Icon(Icons.storage_outlined, color: Theme.of(context).colorScheme.primary),
              title: Text('ローカルモード使用中', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
              subtitle: const Text('データはこのデバイスのみに保存されます', style: TextStyle(fontSize: 11)),
            ),
            const Divider(height: 1, indent: 16),
            ListTile(
              leading: Icon(Icons.cloud_upload_outlined, color: Theme.of(context).colorScheme.primary),
              title: Text('クラウドに移行', style: TextStyle(color: Theme.of(context).colorScheme.primary)),
              subtitle: const Text('アカウントを作成してデータをクラウドに移行します', style: TextStyle(fontSize: 11)),
              trailing: const Icon(Icons.chevron_right, color: Color(0xFF8888AA)),
              onTap: () => context.push('/migrate'),
            ),
            const Divider(height: 1, indent: 16),
            ListTile(
              leading: const Icon(Icons.cloud_outlined, color: Color(0xFF8888AA)),
              title: const Text('最初の画面に戻る', style: TextStyle(color: Color(0xFF8888AA))),
              subtitle: const Text('モード選択をやり直せます', style: TextStyle(fontSize: 11)),
              onTap: () async {
                await AppStorage.clearMode();
                if (context.mounted) context.go('/welcome');
              },
            ),
          ]
          else
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.redAccent),
              title: const Text('ログアウト', style: TextStyle(color: Colors.redAccent)),
              onTap: () async {
                await supabase.auth.signOut();
                if (context.mounted) context.go('/auth');
              },
            ),
          const Divider(height: 1, indent: 16),
          ListTile(
            leading: const Icon(Icons.delete_sweep_outlined, color: Colors.redAccent),
            title: const Text('記録を全削除', style: TextStyle(color: Colors.redAccent)),
            subtitle: const Text('すべての記録を削除します（取り消し不可）', style: TextStyle(fontSize: 11)),
            onTap: () => _confirmDeleteAll(context),
          ),
          if (!AppStorage.isLocalMode) ...[
            const Divider(height: 1, indent: 16),
            ListTile(
              leading: const Icon(Icons.manage_accounts_outlined, color: Colors.redAccent),
              title: const Text('アカウントを削除', style: TextStyle(color: Colors.redAccent)),
              subtitle: const Text('記録・アカウントをすべて削除します（取り消し不可）', style: TextStyle(fontSize: 11)),
              onTap: () => _confirmDeleteAccount(context),
            ),
          ],
        ],
      ),
    );
  }
}
