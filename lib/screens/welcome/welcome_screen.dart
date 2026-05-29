import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/local_storage.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _isLoading = false;

  Future<void> _goLocal() async {
    await AppStorage.setMode('local');
    if (mounted) context.go('/home');
  }

  Future<void> _goSupabase() async {
    setState(() => _isLoading = true);
    try {
      await dotenv.load();
      await Supabase.initialize(
        url: dotenv.env['SUPABASE_URL']!,
        anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
      );
      await AppStorage.setMode('supabase');
      if (mounted) context.go('/auth');
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Supabaseの設定が必要です (.envを確認してください)')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              const Spacer(flex: 2),
              Icon(
                Icons.timer_outlined,
                size: 72,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 20),
              const Text(
                'TRACK RECORD',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 2.5),
              ),
              const SizedBox(height: 8),
              const Text(
                '陸上タイムを記録・分析する',
                style: TextStyle(fontSize: 14, color: Color(0xFF8888AA)),
              ),
              const Spacer(flex: 2),
              _ModeCard(
                icon: Icons.cloud_outlined,
                title: 'ログイン / アカウント登録',
                description: 'クラウドに保存。\n複数端末やアプリ版とデータを共有できます。',
                onTap: _goSupabase,
                highlighted: true,
              ),
              const SizedBox(height: 12),
              _ModeCard(
                icon: Icons.phone_iphone_outlined,
                title: '登録なしで使う',
                description: 'このブラウザのみに保存。すぐ使えます。\n※ キャッシュ消去するとデータも消えます',
                onTap: _goLocal,
                highlighted: false,
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;
  final bool highlighted;

  const _ModeCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    required this.highlighted,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final iconColor = highlighted ? primary : const Color(0xFF8888AA);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: highlighted
              ? primary.withValues(alpha: 0.12)
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: highlighted
                ? primary.withValues(alpha: 0.45)
                : Colors.white.withValues(alpha: 0.07),
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 30, color: iconColor),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: highlighted ? primary : Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: const TextStyle(
                        fontSize: 12, color: Color(0xFF8888AA), height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward_ios,
                size: 13, color: highlighted ? primary : const Color(0xFF5A5A6E)),
          ],
        ),
      ),
    );
  }
}
