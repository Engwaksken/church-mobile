import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/remote_view.dart';

/// The Word for today, with its reflection and prayer. [onMore] adds a button to earlier verses.
class TodayWordCard extends StatelessWidget {
  const TodayWordCard({super.key, required this.verse, this.onMore});

  final Map<String, dynamic> verse;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFFFFBF1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: AppColors.gold.withValues(alpha: .45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_stories_outlined, color: AppColors.gold, size: 22),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('THE WORD FOR TODAY', style: TextStyle(color: AppColors.goldText, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 1)),
                ),
                Icon(Icons.format_quote_rounded, color: AppColors.gold.withValues(alpha: .6), size: 30),
              ],
            ),
            const SizedBox(height: 12),
            _VerseText(verse: verse, fontSize: 18.5),
            if (onMore != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                key: const Key('moreVerses'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: onMore,
                icon: const Icon(Icons.menu_book_outlined, size: 18),
                label: const Text('More verses'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Verse, reference, reflection and prayer.
class _VerseText extends StatelessWidget {
  const _VerseText({required this.verse, this.fontSize = 16});

  final Map<String, dynamic> verse;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final translation = asText(verse['translation']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          asText(verse['verse_text']),
          style: TextStyle(fontFamily: 'serif', fontSize: fontSize, fontStyle: FontStyle.italic, height: 1.55, color: const Color(0xFF2A2233)),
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
            TodayWordCard(verse: today),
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
