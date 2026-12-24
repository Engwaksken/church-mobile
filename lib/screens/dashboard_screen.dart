import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/remote_view.dart';
import '../widgets/ui.dart';
import 'home_shell.dart';
import 'notifications_screen.dart';
import 'staff_pledges_screen.dart';
import 'word_views.dart';
import 'work_screen.dart';
import 'worship_screen.dart';

/// Home: welcome, the Word for today and the latest service summary first, then the staff member's work,
/// announcements, upcoming programs and last the member's pledges.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.onOpen});

  /// Shows another part of the app (and an inner tab).
  final void Function(Section section, [int? tab]) onOpen;

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    final api = session.api;
    return Scaffold(
      appBar: AppBar(
        leading: const MenuButton(),
        title: const Text('Home'),
        actions: [if (context.watch<Session>().account.isMember) const NotificationBell()],
      ),
      body: RemoteView(
        load: () async {
          final data = await api.get('dashboard');
          // Keep the menu and tabs in step with permissions changed on the website.
          session.updateAccount(data['account']);
          return data;
        },
        builder: (context, data) {
          final account = context.watch<Session>().account;
          final member = asMap(data['member']);
          final verses = List<Map<String, dynamic>>.from(data['verses'] as List? ?? []);
          final summary = asMap(data['service_summary']);
          final pledges = asMap(data['pledges']);
          final work = asMap(data['work']);
          final announcements = List<Map<String, dynamic>>.from(data['announcements'] as List? ?? []);
          final programs = List<Map<String, dynamic>>.from(data['programs'] as List? ?? []);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              _Welcome(member: member, account: account),
              // The server puts the Word for today first.
              if (verses.isNotEmpty) TodayWordCard(verse: verses.first, reading: asMap(data['word_reading']), onMore: () => onOpen(Section.worship, WorshipScreen.wordTab)),
              if (account.hasWork) ...[
                SectionTitle('My work', trailing: TextButton(onPressed: () => onOpen(Section.work), child: const Text('All tasks'))),
                _WorkSummary(work: work, account: account),
              ],
              _Shortcuts(onOpen: onOpen),
              if (summary.isNotEmpty) ...[
                SectionTitle('From our last service', trailing: TextButton(onPressed: () => onOpen(Section.worship, WorshipScreen.summariesTab), child: const Text('All'))),
                ServiceSummaryCard(summary: summary, initiallyExpanded: !account.hasWork),
              ],
              SectionTitle('Announcements', trailing: TextButton(onPressed: () => onOpen(Section.church, 0), child: const Text('All'))),
              if (announcements.isEmpty) const EmptyNote(icon: Icons.notifications_none, text: 'No announcements right now.'),
              for (final a in announcements) _AnnouncementCard(announcement: a),
              const SectionTitle('Upcoming programs'),
              if (programs.isEmpty) const EmptyNote(icon: Icons.event_busy, text: 'No upcoming programs.'),
              for (final p in programs) _ProgramCard(program: p),
              if (account.isMember) ...[
                SectionTitle('My pledges', trailing: TextButton(onPressed: () => onOpen(Section.giving, 0), child: const Text('View'))),
                _PledgeSummary(pledges: pledges),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.member, required this.account});

  final Map<String, dynamic> member;
  final Account account;

  @override
  Widget build(BuildContext context) {
    final firstName = asText(member['full_name'], account.fullName.isEmpty ? 'friend' : account.fullName).split(' ').first;
    final role = account.role;
    Widget tag(String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: AppColors.field, borderRadius: BorderRadius.circular(20)),
          child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.purple)),
        );
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'Good morning' : (hour < 17 ? 'Good afternoon' : 'Good evening');
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$greeting, $firstName', style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700, height: 1.2)),
                const SizedBox(height: 3),
                Text(
                  formatDate(DateTime.now().toIso8601String(), 'EEEE, d MMMM'),
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                if (account.isMember || role.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (account.isMember) tag('Member No: ${asText(member['member_no'], '-')}'),
                      if (role.isNotEmpty && role.toLowerCase() != 'member') tag(role),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          const ChurchLogo(size: 52),
        ],
      ),
    );
  }
}

/// Shortcuts to what members open most.
class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.onOpen});

  final void Function(Section section, [int? tab]) onOpen;

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, Section, int)>[
      (Icons.menu_book_outlined, 'Summaries', Section.worship, WorshipScreen.summariesTab),
      (Icons.library_music_outlined, 'Songs', Section.worship, WorshipScreen.songsTab),
      (Icons.event_outlined, 'Programs', Section.church, 1),
      (Icons.health_and_safety_outlined, 'Health', Section.church, 2),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(AppRadius.card),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  onTap: () => onOpen(item.$3, item.$4),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                    child: Column(
                      children: [
                        IconBadge(item.$1, size: 42),
                        const SizedBox(height: 8),
                        Text(item.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Quick actions and figures for the tools assigned to a staff member or leader.
class _WorkSummary extends StatelessWidget {
  const _WorkSummary({required this.work, required this.account});

  final Map<String, dynamic> work;
  final Account account;

  @override
  Widget build(BuildContext context) {
    final pledges = asMap(work['pledges']);
    final offertory = asMap(work['offertory']);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    void openWork() => Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkScreen(embedded: false)));
    final actions = <(IconData, String, VoidCallback)>[
      if (account.canManagePledges) ...[
        (Icons.handshake_outlined, 'Pledges', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffPledgesScreen()))),
        (Icons.add_task, 'New pledge', () => openNewPledge(context)),
      ],
      for (final tool in Account.collectionTools)
        if (account.can(tool) && collectionTools.containsKey(tool) && !(tool == 'pledge_payment' && account.canManagePledges))
          (collectionTools[tool]!.$2, collectionTools[tool]!.$1.replaceFirst('Record ', ''), openWork),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (pledges.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(child: _Figure(label: 'Pledges paid this month', value: ugx(pledges['paid_this_month']))),
                  Container(width: 1, height: 36, color: AppColors.outline),
                  const SizedBox(width: 16),
                  Expanded(child: _Figure(label: 'Outstanding balance', value: ugx(pledges['balance']))),
                ],
              ),
              const SizedBox(height: 4),
              Text('${asText(pledges['open'], '0')} open pledges', style: TextStyle(color: muted, fontSize: 13)),
              const Divider(height: 24),
            ],
            if (offertory.isNotEmpty) ...[
              Row(
                children: [
                  Expanded(child: _Figure(label: 'Offertory this month', value: ugx(offertory['this_month']))),
                  Container(width: 1, height: 36, color: AppColors.outline),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _Figure(
                      label: offertory['last_date'] == null ? 'Last offertory' : 'Last · ${formatDate(offertory['last_date'], 'd MMM')}',
                      value: offertory['last_date'] == null ? '-' : ugx(offertory['last_total']),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final a in actions) ActionChip(avatar: Icon(a.$1, size: 18), label: Text(a.$2), onPressed: a.$3)],
            ),
          ],
        ),
      ),
    );
  }
}

class _PledgeSummary extends StatelessWidget {
  const _PledgeSummary({required this.pledges});

  final Map<String, dynamic> pledges;

  @override
  Widget build(BuildContext context) {
    final pledged = asDouble(pledges['total_pledged']);
    final paid = asDouble(pledges['total_paid']);
    if (pledged <= 0) return const EmptyNote(icon: Icons.handshake_outlined, text: 'You have no pledges recorded.');
    final progress = (paid / pledged).clamp(0.0, 1.0);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconBadge(Icons.handshake_outlined),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Paid so far', style: TextStyle(color: muted, fontSize: 13.5)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(ugx(paid), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 22)),
                      ),
                    ],
                  ),
                ),
                Pill('${(progress * 100).round()}%'),
              ],
            ),
            const SizedBox(height: 16),
            LinearProgressIndicator(value: progress, minHeight: 10, borderRadius: BorderRadius.circular(5)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(child: _Figure(label: 'Pledged', value: ugx(pledged))),
                Container(width: 1, height: 36, color: AppColors.outline),
                const SizedBox(width: 16),
                Expanded(child: _Figure(label: 'Balance', value: ugx(pledges['balance']))),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
      ],
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.announcement});

  final Map<String, dynamic> announcement;

  @override
  Widget build(BuildContext context) {
    final priority = asText(announcement['priority']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnnouncementIcon(priority),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(asText(announcement['title']), style: Theme.of(context).textTheme.titleMedium),
                      ?Pill.priority(priority),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    asText(announcement['message']),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgramCard extends StatelessWidget {
  const _ProgramCard({required this.program});

  final Map<String, dynamic> program;

  @override
  Widget build(BuildContext context) {
    final p = program;
    final meta = [formatDate(p['program_date'], 'EEEE'), formatTime(p['start_time']), asText(p['venue'])].where((s) => s.isNotEmpty && s != '-').join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            DateBadge(p['program_date']),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(asText(p['title']), style: Theme.of(context).textTheme.titleMedium),
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(meta, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13.5)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
