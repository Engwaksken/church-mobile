import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/remote_view.dart';
import '../widgets/ui.dart';

/// The Word for today: verse, reflection and prayer on the brand gradient, then the member's reading week.
/// [onMore] adds a button to more verses. [reading] is null for staff, or until the website is set up for it.
class TodayWordCard extends StatelessWidget {
  const TodayWordCard({super.key, required this.verse, this.reading, this.onMore});

  final Map<String, dynamic> verse;
  final Map<String, dynamic>? reading;
  final VoidCallback? onMore;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: '"${asText(verse['verse_text'])}" - ${asText(verse['reference'])} (${asText(verse['translation'])})'));
    messenger.showSnackBar(const SnackBar(content: Text('Verse copied. Paste it in a message to share it.')));
  }

  @override
  Widget build(BuildContext context) {
    final buttonStyle = OutlinedButton.styleFrom(
      foregroundColor: Colors.white,
      side: BorderSide(color: Colors.white.withValues(alpha: .4)),
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: const StadiumBorder(),
    );
    final week = asMap(reading);
    return Column(
      children: [
        BrandPanel(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.auto_stories, color: AppColors.gold, size: 20),
                  SizedBox(width: 8),
                  Text('The Word for Today', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                ],
              ),
              const SizedBox(height: 16),
              Text(asText(verse['verse_text']), style: const TextStyle(fontFamily: 'serif', fontSize: 21, height: 1.5)),
              const SizedBox(height: 12),
              Text.rich(TextSpan(children: [
                TextSpan(text: asText(verse['reference']), style: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.w700, fontSize: 16)),
                TextSpan(text: '  ${asText(verse['translation'])}', style: TextStyle(color: Colors.white.withValues(alpha: .8), fontSize: 13)),
              ])),
              _Part('Think about it', verse['reflection']),
              _Part('Pray', verse['prayer_point']),
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(key: const Key('copyVerse'), style: buttonStyle, onPressed: () => _copy(context), icon: const Icon(Icons.copy, size: 18), label: const Text('Copy')),
                  if (onMore != null)
                    OutlinedButton.icon(key: const Key('moreVerses'), style: buttonStyle, onPressed: onMore, icon: const Icon(Icons.menu_book_outlined, size: 18), label: const Text('More verses')),
                ],
              ),
            ],
          ),
        ),
        if (week.isNotEmpty) ReadingWeek(reading: week),
      ],
    );
  }
}

/// The days this week on which the member read the Word, and the button to mark today.
class ReadingWeek extends StatefulWidget {
  const ReadingWeek({super.key, required this.reading});

  final Map<String, dynamic> reading;

  @override
  State<ReadingWeek> createState() => _ReadingWeekState();
}

class _ReadingWeekState extends State<ReadingWeek> {
  late Map<String, dynamic> _reading = widget.reading;
  bool _saving = false;

  @override
  void didUpdateWidget(ReadingWeek old) {
    super.didUpdateWidget(old);
    if (!identical(old.reading, widget.reading) && !_saving) _reading = widget.reading;
  }

  Future<void> _markRead() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final data = await context.read<Session>().api.post('mark_word_read', {});
      if (mounted) setState(() => _reading = asMap(data['reading']));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final days = List<Map<String, dynamic>>.from(_reading['week'] as List? ?? []);
    final readToday = _reading['read_today'] == true;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(asText(_reading['message']), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final d in days)
                  Semantics(
                    label: '${formatDate(d['date'], 'EEEE')}, ${d['read'] == true ? 'read' : 'not read'}',
                    excludeSemantics: true,
                    child: Column(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: d['read'] == true ? AppColors.gold : AppColors.field,
                            border: d['today'] == true ? Border.all(color: AppColors.purple, width: 2) : null,
                          ),
                          child: d['read'] == true ? const Icon(Icons.check, size: 18, color: AppColors.purpleDark) : null,
                        ),
                        const SizedBox(height: 4),
                        Text(formatDate(d['date'], 'E'), style: TextStyle(fontSize: 12, color: muted, fontWeight: d['today'] == true ? FontWeight.w700 : FontWeight.w400)),
                      ],
                    ),
                  ),
              ],
            ),
            if (!readToday) ...[
              const SizedBox(height: 16),
              FilledButton.icon(key: const Key('markWordRead'), onPressed: _saving ? null : _markRead, icon: const Icon(Icons.check), label: const Text('I have read it')),
            ],
          ],
        ),
      ),
    );
  }
}

/// Verse, reference, reflection and prayer.
class _VerseText extends StatelessWidget {
  const _VerseText({required this.verse});

  final Map<String, dynamic> verse;

  @override
  Widget build(BuildContext context) {
    final translation = asText(verse['translation']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          asText(verse['verse_text']),
          style: const TextStyle(fontFamily: 'serif', fontSize: 17, height: 1.55, color: Color(0xFF2A2233)),
        ),
        const SizedBox(height: 10),
        Text(
          '— ${asText(verse['reference'])}${translation.isEmpty ? '' : ' ($translation)'}',
          style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.purple, fontSize: 14.5),
        ),
        _Part('Reflection', verse['reflection']),
        _Part('Prayer', verse['prayer_point']),
      ],
    );
  }
}

/// A headed paragraph; nothing when there is no text.
class _Part extends StatelessWidget {
  const _Part(this.title, this.text);

  final String title;
  final Object? text;

  @override
  Widget build(BuildContext context) {
    final body = asText(text);
    if (body.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 3),
          Text(body, style: const TextStyle(height: 1.55)),
        ],
      ),
    );
  }
}

/// What was taught at one service: readings, lessons and how to live it.
class ServiceSummaryCard extends StatelessWidget {
  const ServiceSummaryCard({super.key, required this.summary, this.initiallyExpanded = false});

  final Map<String, dynamic> summary;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final title = asText(summary['title']);
    final preacher = asText(summary['preacher']);
    final recording = asText(summary['recording_url']);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        tilePadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        expandedAlignment: Alignment.topLeft,
        title: Text(asText(summary['theme'], title), style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(formatDate(summary['service_date'], 'EEEE, d MMM y'), style: TextStyle(color: muted, fontSize: 13.5)),
        children: [
          Text([title, if (preacher.isNotEmpty) 'Preacher: $preacher'].where((s) => s.isNotEmpty).join(' · '), style: TextStyle(color: muted)),
          _Part('Readings', summary['readings']),
          _Part('What we learnt', summary['lessons']),
          _Part('Live it this week', summary['recommendations']),
          if (recording.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Recording', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 3),
            SelectableText(recording, style: const TextStyle(color: AppColors.purple)),
          ],
        ],
      ),
    );
  }
}

/// The Word for today, then other recent verses.
class DailyWordView extends StatelessWidget {
  const DailyWordView({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return RemoteView(
      load: () => api.get('daily_word'),
      builder: (context, data) {
        final today = asMap(data['today']);
        final items = List<Map<String, dynamic>>.from(data['items'] as List? ?? []);
        if (today.isEmpty) return const MessageView(icon: Icons.auto_stories_outlined, message: 'No verses have been published yet. Please check again soon.');
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TodayWordCard(verse: today, reading: asMap(data['reading'])),
            if (items.isNotEmpty) const SectionTitle('More verses'),
            for (final v in items)
              Card(
                child: Padding(padding: const EdgeInsets.all(16), child: _VerseText(verse: v)),
              ),
          ],
        );
      },
    );
  }
}

/// Summaries of past services, newest first.
class ServiceSummariesView extends StatelessWidget {
  const ServiceSummariesView({super.key});

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return RemoteView(
      load: () => api.get('service_summaries'),
      builder: (context, data) {
        final items = List<Map<String, dynamic>>.from(data['items'] as List? ?? []);
        if (items.isEmpty) return const MessageView(icon: Icons.menu_book_outlined, message: 'No service summaries have been published yet.');
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [for (final (i, s) in items.indexed) ServiceSummaryCard(summary: s, initiallyExpanded: i == 0)],
        );
      },
    );
  }
}
