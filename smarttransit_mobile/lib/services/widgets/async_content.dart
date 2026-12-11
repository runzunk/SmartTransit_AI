import 'package:flutter/material.dart';

class AsyncContent<T> extends StatelessWidget {
  const AsyncContent({
    super.key,
    required this.future,
    required this.itemBuilder,
    required this.emptyMessage,
    required this.onRetry,
  });

  final Future<List<T>> future;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final String emptyMessage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<T>>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.cloud_off_outlined, size: 42),
                const SizedBox(height: 12),
                Text('${snapshot.error}', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ),
        );
      }
      final items = snapshot.data ?? <T>[];
      if (items.isEmpty) {
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 160),
            Center(child: Text(emptyMessage)),
          ],
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 4),
        itemBuilder: (context, index) => itemBuilder(context, items[index]),
      );
    },
  );
}

class AccountMenu extends StatelessWidget {
  const AccountMenu({
    super.key,
    required this.fullName,
    required this.role,
    required this.onSignOut,
  });

  final String fullName, role;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: 'Account',
    icon: const Icon(Icons.account_circle_outlined),
    onSelected: (value) async {
      if (value == 'logout') await onSignOut();
    },
    itemBuilder: (context) => [
      PopupMenuItem(enabled: false, child: Text('$fullName\n$role')),
      const PopupMenuItem(value: 'logout', child: Text('Sign out')),
    ],
  );
}
