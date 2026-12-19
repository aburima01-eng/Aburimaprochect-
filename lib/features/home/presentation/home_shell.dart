import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.chat_bubble_outline),
      label: 'الدردشات',
    ),
    NavigationDestination(icon: Icon(Icons.call_outlined), label: 'المكالمات'),
    NavigationDestination(
      icon: Icon(Icons.person_outline),
      label: 'الملف الشخصي',
    ),
    NavigationDestination(
      icon: Icon(Icons.settings_outlined),
      label: 'الإعدادات',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final pages = [
      const _WorkingScreen(title: 'الدردشات', icon: Icons.chat_bubble_outline),
      const _WorkingScreen(title: 'المكالمات', icon: Icons.call_outlined),
      const _WorkingScreen(title: 'الملف الشخصي', icon: Icons.person_outline),
      const _WorkingScreen(title: 'الإعدادات', icon: Icons.settings_outlined),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_destinations[_index].label),
          actions: [
            IconButton(
              tooltip: 'تسجيل الخروج',
              onPressed: () async {
                await Supabase.instance.client.auth.signOut();
              },
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: wide
            ? Row(
                children: [
                  NavigationRail(
                    selectedIndex: _index,
                    onDestinationSelected: (value) =>
                        setState(() => _index = value),
                    labelType: NavigationRailLabelType.all,
                    destinations: const [
                      NavigationRailDestination(
                        icon: Icon(Icons.chat_bubble_outline),
                        label: Text('الدردشات'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.call_outlined),
                        label: Text('المكالمات'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.person_outline),
                        label: Text('الملف الشخصي'),
                      ),
                      NavigationRailDestination(
                        icon: Icon(Icons.settings_outlined),
                        label: Text('الإعدادات'),
                      ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: pages[_index]),
                ],
              )
            : pages[_index],
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: _index,
                onDestinationSelected: (value) =>
                    setState(() => _index = value),
                destinations: _destinations,
              ),
      ),
    );
  }
}

class _WorkingScreen extends StatelessWidget {
  const _WorkingScreen({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
        ],
      ),
    );
  }
}
