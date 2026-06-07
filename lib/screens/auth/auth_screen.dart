import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/local_storage.dart';
import '../../core/supabase_client.dart';

class AuthScreen extends StatefulWidget {
  final bool migrate;
  const AuthScreen({super.key, this.migrate = false});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _usernameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLogin = true;
  bool _isLoading = false;
  bool _showPassword = false;
  String _migrateStatus = '';

  @override
  void initState() {
    super.initState();
    if (widget.migrate) {
      _isLogin = false;
      _usernameController.text = AppStorage.displayName;
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      if (_isLogin) {
        await supabase.auth.signInWithPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
      } else {
        final res = await supabase.auth.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
        if (res.session == null) {
          throw AuthException('メール確認が必要な設定になっています。Supabase のメール確認をOFFにしてください。');
        }
        if (res.user != null) {
          await supabase.from('profiles').insert({
            'id': res.user!.id,
            'username': _usernameController.text.trim(),
            'display_name': _usernameController.text.trim(),
          });

          if (widget.migrate) {
            await _migrateLocalData(res.user!.id);
          }
        }
      }
      if (mounted) {
        if (widget.migrate) {
          await AppStorage.setMode('supabase');
        }
        context.go('/home');
      }
    } on AuthException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() { _isLoading = false; _migrateStatus = ''; });
    }
  }

  Future<void> _migrateLocalData(String userId) async {
    final records = AppStorage.getRecords();
    if (records.isEmpty) return;
    setState(() => _migrateStatus = '記録を移行中... (${records.length}件)');
    final data = records.map((r) => {
      'user_id': userId,
      'event': r.event,
      'time_seconds': r.timeSeconds,
      'wind_speed': r.windSpeed,
      'lane': r.lane,
      'meet_name': r.meetName,
      'location': r.location,
      'notes': r.notes,
      'recorded_at': DateFormat('yyyy-MM-dd').format(r.recordedAt),
    }).toList();
    await supabase.from('time_records').insert(data);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () {
                    if (widget.migrate) {
                      Navigator.of(context).pop();
                    } else {
                      AppStorage.clearMode();
                      context.go('/welcome');
                    }
                  },
                  icon: const Icon(Icons.arrow_back, size: 16),
                  label: Text(widget.migrate ? '設定に戻る' : '最初の画面に戻る'),
                  style: TextButton.styleFrom(foregroundColor: const Color(0xFF8888AA)),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'スプリント記録',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: Theme.of(context).colorScheme.primary,
                            letterSpacing: 2,
                          ),
                        ),
                        const Text(
                          '陸上短距離タイム管理',
                          style: TextStyle(fontSize: 12, color: Color(0xFF8888AA)),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 48),
                Text(
                  widget.migrate ? 'クラウドに移行' : (_isLogin ? 'ログイン' : '新規登録'),
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  widget.migrate
                      ? 'アカウントを作成してローカルの記録をクラウドに移行します'
                      : (_isLogin ? 'アカウントにサインインしてください' : 'アカウントを作成してください'),
                  style: const TextStyle(color: Color(0xFF8888AA)),
                ),
                const SizedBox(height: 32),
                if (!_isLogin) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C1C28),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF8888AA), width: 0.5),
                    ),
                    child: const Text(
                      '⚠ メールアドレスの確認メールは送信されません。\nパスワードのリセット機能もないため、パスワードは必ずメモしておいてください（6文字以上）。',
                      style: TextStyle(fontSize: 12, color: Color(0xFF8888AA), height: 1.6),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _usernameController,
                    decoration: const InputDecoration(labelText: 'ユーザー名'),
                    validator: (v) => (v == null || v.isEmpty) ? '入力してください' : null,
                  ),
                  const SizedBox(height: 16),
                ],
                TextFormField(
                  controller: _emailController,
                  decoration: const InputDecoration(labelText: 'メールアドレス'),
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) => (v == null || !v.contains('@')) ? '正しいメールアドレスを入力してください' : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  decoration: InputDecoration(
                    labelText: 'パスワード',
                    suffixIcon: IconButton(
                      icon: Icon(_showPassword ? Icons.visibility_off : Icons.visibility,
                          size: 20, color: const Color(0xFF8888AA)),
                      onPressed: () => setState(() => _showPassword = !_showPassword),
                    ),
                  ),
                  obscureText: !_showPassword,
                  validator: (v) => (v == null || v.length < 6) ? '6文字以上で入力してください' : null,
                ),
                const SizedBox(height: 32),
                if (_migrateStatus.isNotEmpty) ...[
                  Center(
                    child: Text(_migrateStatus, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.primary)),
                  ),
                  const SizedBox(height: 12),
                ],
                SafeArea(
                  top: false,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _submit,
                    child: _isLoading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                          )
                        : Text(widget.migrate ? '移行する' : (_isLogin ? 'ログイン' : '登録する')),
                  ),
                ),
                if (!widget.migrate) ...[
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() => _isLogin = !_isLogin),
                      child: Text(
                        _isLogin ? 'アカウントをお持ちでない方はこちら' : 'すでにアカウントをお持ちの方',
                        style: TextStyle(color: Theme.of(context).colorScheme.primary),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
