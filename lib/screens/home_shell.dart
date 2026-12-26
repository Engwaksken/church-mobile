import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/prayer_reminder.dart';
import 'church_screen.dart';
import 'dashboard_screen.dart';
import 'edit_profile_screen.dart';
import 'giving_screen.dart';
import 'notes_screen.dart';
import 'notification_settings_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'staff_pledges_screen.dart';
import 'work_screen.dart';
import 'worship_screen.dart';

/// Main areas of the app. Which ones appear depends on the signed-in account.
enum Section { home, giving, work, worship, church, profile }

/// Bottom navigation for an account (at most five). The Word comes right after Home for everyone; then members
/// get their pledges and staff get Work. A member who also has staff work finds their pledges in the menu.
List<Section> sectionsFor(Account account) {
  final member = account.isMember;
  final work = account.hasWork;
  if (member && work) return const [Section.home, Section.worship, Section.work, Section.church, Section.profile];
  if (member) return const [Section.home, Section.worship, Section.giving, Section.church, Section.profile];
  return const [Section.home, Section.worship, Section.work, Section.church, Section.profile];
}

/// Main app with bottom navigation and a side menu. Tabs are created on first visit and then kept alive.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  /// Opens the side menu from any screen inside the shell.
  static void openMenu(BuildContext context) => context.findAncestorStateOfType<_HomeShellState>()?._scaffold.currentState?.openDrawer();

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final _scaffold = GlobalKey<ScaffoldState>();
  Section _current = Section.home;
  final _visited = <Section>{Section.home};

  /// Inner tab to open per section, and a counter that rebuilds the section when the menu asks for another tab.
  final _initialTabs = <Section, int>{};
  final _versions = <Section, int>{};

  static const _labels = <Section, (String, IconData, IconData)>{
    Section.home: ('Home', Icons.home_outlined, Icons.home),
    Section.giving: ('Pledges', Icons.handshake_outlined, Icons.handshake),
    Section.work: ('Work', Icons.work_outline, Icons.work),
    Section.worship: ('Word', Icons.menu_book_outlined, Icons.menu_book),
    Section.church: ('Church', Icons.campaign_outlined, Icons.campaign),
    Section.profile: ('Profile', Icons.person_outline, Icons.person),
  };

  Widget _page(Section s, {bool embedded = true}) {
    final key = ValueKey('${s.name}-${_versions[s] ?? 0}-$embedded');
    final tab = _initialTabs[s] ?? 0;
    return switch (s) {
      Section.home => DashboardScreen(key: key, onOpen: _open),
      Section.giving => GivingScreen(key: key, initialTab: tab),
      Section.work => WorkScreen(key: key, embedded: embedded),
      Section.worship => WorshipScreen(key: key, initialTab: tab),
      Section.church => ChurchScreen(key: key, initialTab: tab),
      Section.profile => ProfileScreen(key: key),
    };
  }

  /// Closes the menu and shows [section], on inner [tab] when given. A section that is not in the
  /// bottom navigation opens as its own page.
  void _open(Section section, [int? tab]) {
    _scaffold.currentState?.closeDrawer();
    final sections = sectionsFor(context.read<Session>().account);
    // Rebuilt every time, since the user may have swiped to another tab since it was opened.
    if (tab != null) {
      _initialTabs[section] = tab;
      _versions[section] = (_versions[section] ?? 0) + 1;
    }
    if (!sections.contains(section)) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => _page(section, embedded: false)));
      return;
    }
    setState(() {
      _current = section;
      _visited.add(section);
    });
  }

  /// Closes the menu, then runs [action] with the shell's context (the menu's own context goes away when it closes).
  void _run(void Function(BuildContext context) action) {
    _scaffold.currentState?.closeDrawer();
    action(context);
  }

  @override
  Widget build(BuildContext context) {
    final account = context.watch<Session>().account;
    final sections = sectionsFor(account);
    // Permissions can change while signed in; fall back to Home if the current tab went away.
    if (!sections.contains(_current)) _current = Section.home;
    final index = sections.indexOf(_current);
    return PrayerReminder(child: Scaffold(
      key: _scaffold,
      drawer: _Menu(open: _open, run: _run, current: _current),
      body: IndexedStack(
        index: index,
        children: [for (final s in sections) _visited.contains(s) ? _page(s) : const SizedBox.shrink()],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.outline))),
        child: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) => setState(() {
            _current = sections[i];
            _visited.add(_current);
          }),
          destinations: [
            for (final s in sections)
              NavigationDestination(key: Key('nav-${s.name}'), icon: Icon(_labels[s]!.$2), selectedIcon: Icon(_labels[s]!.$3), label: _labels[s]!.$1),
          ],
        ),
      ),
    ));
  }
}

/// Menu button for the app bar of each main screen.
class MenuButton extends StatelessWidget {
  const MenuButton({super.key});

  @override
  Widget build(BuildContext context) {
    // Screens opened as their own page (outside the shell) show a back button instead.
    if (context.findAncestorStateOfType<_HomeShellState>() == null) return const BackButton();
    return IconButton(icon: const Icon(Icons.menu), tooltip: 'Menu', onPressed: () => HomeShell.openMenu(context));
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.open, required this.run, required this.current});

  final void Function(Section section, [int? tab]) open;
  final void Function(void Function(BuildContext context) action) run;
  final Section current;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final account = session.account;
    final m = session.member;
    final name = session.displayName;
    final photo = asText(m['photo_url']);
    final role = account.role.isNotEmpty ? account.role : asText(m['assigned_role']);
    final scheme = Theme.of(context).colorScheme;
    final idLine = account.isMember
        ? 'Member No. ${asText(m['member_no'], '-')}'
        : (account.username.isNotEmpty ? '@${account.username}' : 'Church staff');

    Widget tile(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1), child: child);
    Widget item(IconData icon, String label, Section section, [int? tab]) => tile(ListTile(
          leading: Icon(icon),
          title: Text(label),
          selected: tab == null && current == section,
          dense: tab != null,
          contentPadding: EdgeInsets.only(left: tab == null ? 16 : 24, right: 16),
          onTap: () => open(section, tab),
        ));
    Widget action(IconData icon, String label, Widget Function() page, {Key? key}) => tile(ListTile(
          key: key,
          leading: Icon(icon),
          title: Text(label),
          onTap: () => run((context) => Navigator.push(context, MaterialPageRoute(builder: (_) => page()))),
        ));
    Widget heading(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(28, 18, 16, 6),
          child: Text(text.toUpperCase(), style: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w700, fontSize: 12.5, letterSpacing: 1)),
        );

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            decoration: const BoxDecoration(gradient: AppColors.brandGradient),
            padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 24, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: const BoxDecoration(color: AppColors.gold, shape: BoxShape.circle),
                  child: CircleAvatar(
                    radius: 30,
                    backgroundColor: Colors.white,
                    foregroundImage: photo.isEmpty ? null : NetworkImage(photo),
                    child: Text(name.substring(0, 1).toUpperCase(), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: AppColors.purple)),
                  ),
                ),
                const SizedBox(height: 14),
                Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 18)),
                const SizedBox(height: 2),
                Text(idLine, style: TextStyle(color: Colors.white.withValues(alpha: .85), fontSize: 13.5)),
                if (role.isNotEmpty && role.toLowerCase() != 'member') ...[
                  const SizedBox(height: 7),
                  DecoratedBox(
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(20)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      child: Text(role, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          item(Icons.home_outlined, 'Home', Section.home),
          heading('Word of God'),
          for (final (i, t) in WorshipScreen.tabs.indexed) item(t.icon, t.label, Section.worship, i),
          if (account.isMember) action(Icons.edit_note, 'My Notes', () => const NotesScreen(), key: const Key('menuNotes')),
          if (account.isMember) ...[
            heading('My pledges & support'),
            for (final (i, t) in GivingScreen.tabs.indexed) item(t.icon, t.label, Section.giving, i),
          ],
          if (account.hasWork) ...[
            heading('Church work'),
            item(Icons.work_outline, 'All tasks', Section.work),
            if (account.canManagePledges) action(Icons.handshake_outlined, 'Manage pledges', () => const StaffPledgesScreen(), key: const Key('menuPledges')),
          ],
          heading('Church'),
          item(Icons.campaign_outlined, 'Announcements', Section.church, 0),
          item(Icons.event_outlined, 'Programs', Section.church, 1),
          item(Icons.health_and_safety_outlined, 'Health Tips', Section.church, 2),
          item(Icons.school_outlined, 'Education Tips', Section.church, 3),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 24, vertical: 10), child: Divider()),
          if (account.isMember) ...[
            action(Icons.notifications_outlined, 'Notifications', () => const NotificationsScreen()),
            action(Icons.tune, 'Notification settings', () => const NotificationSettingsScreen()),
          ],
          item(Icons.person_outline, 'My Profile', Section.profile),
          if (account.isMember) action(Icons.edit_outlined, 'Edit profile', () => const EditProfileScreen()),
          action(Icons.lock_reset, 'Change password', () => const ChangePasswordScreen()),
          tile(ListTile(
            leading: Icon(Icons.logout, color: scheme.error),
            title: Text('Sign out', style: TextStyle(color: scheme.error)),
            onTap: () => run((context) => confirmSignOut(context, context.read<Session>())),
          )),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
