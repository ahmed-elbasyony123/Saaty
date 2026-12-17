import 'package:clerk_flutter/clerk_flutter.dart';
import 'package:flutter/material.dart';

/// Login card shown in Settings when a Clerk publishable key is configured.
class ClerkAccountCard extends StatelessWidget {
  const ClerkAccountCard({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final auth = ClerkAuth.of(context);
    final user = auth.user;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'تسجيل الدخول (Clerk)',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              user != null
                  ? 'أنت مسجّل الدخول.\nمعرّف الحساب: ${user.id}'
                  : 'سجّل الدخول أو أنشئ حساباً لمزامنة يومياتك باسم حسابك.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: user != null
                  ? OutlinedButton.icon(
                      onPressed: () async {
                        await auth.signOut();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم تسجيل الخروج')),
                          );
                        }
                      },
                      icon: const Icon(Icons.logout),
                      label: const Text('تسجيل الخروج'),
                    )
                  : FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => Scaffold(
                              appBar: AppBar(
                                title: const Text('تسجيل الدخول'),
                              ),
                              body: SafeArea(
                                child: ClerkErrorListener(
                                  child: ClerkAuthentication(),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.login),
                      label: const Text('تسجيل الدخول / إنشاء حساب'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
