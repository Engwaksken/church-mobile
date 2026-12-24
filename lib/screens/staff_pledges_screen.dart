import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/pickers.dart';
import '../widgets/remote_view.dart';
import '../widgets/ui.dart';
import 'work_screen.dart';

/// Choices for the pledge screens (zones, services, members, types...), loaded once per visit.
Future<Map<String, dynamic>> _loadOptions(ApiClient api) => api.get('pledge_options');

/// Opens the new-pledge form (Annual Pledge for this year preselected) and returns true when saved.
Future<bool> openNewPledge(BuildContext context, {Map<String, dynamic>? options}) async {
  final api = context.read<Session>().api;
  final messenger = ScaffoldMessenger.of(context);
  Map<String, dynamic> opts;
  try {
    opts = options ?? await _loadOptions(api);
  } on ApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
  if (!context.mounted) return false;
  final saved = await showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => NewPledgeForm(api: api, options: opts),
  );
  if (saved == null) return false;
  messenger.showSnackBar(SnackBar(content: Text('Pledge recorded for pledge no ${asText(saved['pledge_no'])}.')));
  return true;
}

/// Pledge filters shared by the list and the paid-this-month tab.
class _Filters {
  String search = '';
  String status = '';
  String type = '';
  int? year;
  int? zoneId;
  String service = '';
  bool overdue = false;

  Map<String, String> query() => {
    if (search.trim().isNotEmpty) 'search': search.trim(),
    if (status.isNotEmpty) 'status': status,
    if (type.isNotEmpty) 'type': type,
    if (year != null) 'year': '$year',
    if (zoneId != null) 'zone_id': '$zoneId',
    if (service.isNotEmpty) 'service': service,
    if (overdue) 'overdue': '1',
  };

  bool get any => query().isNotEmpty;
}

/// All pledges for staff with pledge permission: filters, totals, pages, details and payments.
class StaffPledgesScreen extends StatefulWidget {
  const StaffPledgesScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<StaffPledgesScreen> createState() => _StaffPledgesScreenState();
}

class _StaffPledgesScreenState extends State<StaffPledgesScreen> {
  late final ApiClient _api = context.read<Session>().api;
  late Future<Map<String, dynamic>> _options = _loadOptions(_api);
  final _filters = _Filters();
  final _listKey = GlobalKey<_PledgeListState>();

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTab.clamp(0, 1),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pledges'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'All pledges'),
              Tab(text: 'Payments'),
            ],
          ),
        ),
        floatingActionButton: FutureBuilder<Map<String, dynamic>>(
          future: _options,
          builder: (context, snap) => FloatingActionButton.extended(
            key: const Key('newPledge'),
            onPressed: snap.hasData
                ? () async {
                    if (await openNewPledge(context, options: snap.data)) _listKey.currentState?.reload();
                  }
                : null,
            icon: const Icon(Icons.add),
            label: const Text('New pledge'),
          ),
        ),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _options,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) {
              return MessageView(
                icon: Icons.cloud_off_outlined,
                message: snap.error.toString(),
                action: FilledButton.icon(onPressed: () => setState(() => _options = _loadOptions(_api)), icon: const Icon(Icons.refresh), label: const Text('Retry')),
              );
            }
            final options = snap.data!;
            return TabBarView(
              children: [
                _PledgeList(key: _listKey, api: _api, options: options, filters: _filters),
                _PaidThisMonth(api: _api, options: options, filters: _filters),
              ],
            );
          },
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ filters */

class _FilterBar extends StatelessWidget {
  const _FilterBar({required this.options, required this.filters, required this.onChanged, this.memberOnly = false});

  final Map<String, dynamic> options;
  final _Filters filters;
  final VoidCallback onChanged;

  /// Only zone and service (for payments).
  final bool memberOnly;

  @override
  Widget build(BuildContext context) {
    final zones = List<Map<String, dynamic>>.from(options['zones'] as List? ?? []);
    final services = List<String>.from(options['services'] as List? ?? []);
    final years = List<int>.from((options['years'] as List? ?? []).map((y) => (y as num).toInt()));
    final types = List<String>.from(options['types'] as List? ?? []);
    final statuses = List<String>.from(options['statuses'] as List? ?? []);
    final zoneName = zones.firstWhere((z) => z['id'] == filters.zoneId, orElse: () => const {})['name'];

    Widget chip<T>(String label, String? value, List<(T?, String)> choices, void Function(T?) set) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: PopupMenuButton<(T?, String)>(
        tooltip: label,
        itemBuilder: (_) => [for (final c in choices) PopupMenuItem(value: c, child: Text(c.$2))],
        onSelected: (c) {
          set(c.$1);
          onChanged();
        },
        child: Chip(
          label: Text(value == null || value.isEmpty ? label : value),
          avatar: Icon(value == null || value.isEmpty ? Icons.filter_list : Icons.check, size: 18),
          backgroundColor: value == null || value.isEmpty ? null : AppColors.goldSoft,
        ),
      ),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          if (!memberOnly) ...[
            chip<String>('Status', filters.status, [(null, 'Any status'), for (final s in statuses) (s, s)], (v) => filters.status = v ?? ''),
            chip<String>('Type', filters.type, [(null, 'Any type'), for (final t in types) (t, t == 'Annual' ? 'Annual Pledge' : t)], (v) => filters.type = v ?? ''),
            chip<int>('Year', filters.year?.toString(), [(null, 'Any year'), for (final y in years) (y, '$y')], (v) => filters.year = v),
          ],
          if (zones.isNotEmpty)
            chip<int>('Zone', zoneName == null ? null : '$zoneName', [(null, 'All zones'), for (final z in zones) ((z['id'] as num).toInt(), asText(z['name']))], (v) => filters.zoneId = v),
          if (services.isNotEmpty) chip<String>('Service', filters.service, [(null, 'All services'), for (final s in services) (s, s)], (v) => filters.service = v ?? ''),
          if (!memberOnly)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: const Text('Overdue'),
                selected: filters.overdue,
                onSelected: (v) {
                  filters.overdue = v;
                  onChanged();
                },
              ),
            ),
        ],
      ),
    );
  }
}

/* ------------------------------------------------------------------ list */

class _PledgeList extends StatefulWidget {
  const _PledgeList({super.key, required this.api, required this.options, required this.filters});

  final ApiClient api;
  final Map<String, dynamic> options;
  final _Filters filters;

  @override
  State<_PledgeList> createState() => _PledgeListState();
}

class _PledgeListState extends State<_PledgeList> with AutomaticKeepAliveClientMixin {
  late final _search = TextEditingController(text: widget.filters.search);
  final _items = <Map<String, dynamic>>[];
  Map<String, dynamic> _stats = const {};
  int _page = 0;
  int _pages = 1;
  int _total = 0;
  bool _loading = false;
  String? _error;
  Timer? _debounce;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    _items.clear();
    _page = 0;
    _pages = 1;
    await _more();
  }

  Future<void> _more() async {
    if (_loading || _page >= _pages) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.api.get('staff_pledges', {...widget.filters.query(), 'page': '${_page + 1}', 'per_page': '30'});
      if (!mounted) return;
      setState(() {
        _items.addAll(List<Map<String, dynamic>>.from(data['items'] as List? ?? []));
        _page = (data['page'] as num?)?.toInt() ?? _page + 1;
        _pages = (data['pages'] as num?)?.toInt() ?? 1;
        _total = (data['total'] as num?)?.toInt() ?? _items.length;
        _stats = asMap(data['stats']);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), () {
      widget.filters.search = value;
      reload();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return RefreshIndicator(
      onRefresh: reload,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) _more();
          return false;
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                key: const Key('pledgeSearch'),
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Pledge no (e.g. 12), name or member no',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          tooltip: 'Clear search',
                          onPressed: () {
                            _search.clear();
                            widget.filters.search = '';
                            reload();
                          },
                        ),
                ),
                onChanged: _onSearch,
                onSubmitted: (v) {
                  _debounce?.cancel();
                  widget.filters.search = v;
                  reload();
                },
              ),
            ),
            _FilterBar(options: widget.options, filters: widget.filters, onChanged: reload),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: _StatsGrid(stats: _stats),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
              child: Text(
                _loading && _items.isEmpty ? 'Loading…' : '$_total pledge${_total == 1 ? '' : 's'}',
                style: TextStyle(color: muted, fontWeight: FontWeight.w600),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.cloud_off_outlined),
                    title: Text(_error!),
                    trailing: TextButton(onPressed: reload, child: const Text('Retry')),
                  ),
                ),
              ),
            if (!_loading && _error == null && _items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: EmptyNote(icon: Icons.search_off, text: 'No pledges match these filters.'),
              ),
            for (final p in _items)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _PledgeCard(
                  pledge: p,
                  onTap: () async {
                    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => PledgeDetailScreen(pledgeId: p['id'] as int)));
                    if (changed == true) reload();
                  },
                ),
              ),
            if (_loading && _items.isNotEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats});

  final Map<String, dynamic> stats;

  @override
  Widget build(BuildContext context) {
    // The server sends money totals to top leaders only; other staff get the counts.
    final tiles = [
      if (stats['total'] != null) ...[
        ('Pledged', ugx(stats['total']), Icons.handshake_outlined),
        ('Paid', ugx(stats['paid']), Icons.check_circle_outline),
        ('Balance', ugx(stats['balance']), Icons.account_balance_wallet_outlined),
        ('Paid this month', ugx(stats['paid_this_month']), Icons.calendar_month_outlined),
        ('This year', ugx(stats['this_year']), Icons.event_note_outlined),
      ],
      ('Open · overdue', '${asText(stats['open'], '0')} · ${asText(stats['overdue'], '0')}', Icons.pending_actions_outlined),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth > 560 ? 3 : 2;
        final w = (c.maxWidth - (cols - 1) * 8) / cols;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in tiles)
              SizedBox(
                width: w,
                child: Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        IconBadge(t.$3, size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t.$1,
                                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(t.$2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PledgeCard extends StatelessWidget {
  const _PledgeCard({required this.pledge, required this.onTap});

  final Map<String, dynamic> pledge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = pledge;
    final pledged = asDouble(p['amount_pledged']);
    final paid = asDouble(p['amount_paid']);
    final progress = pledged <= 0 ? 0.0 : (paid / pledged).clamp(0.0, 1.0);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final meta = [asText(p['zone_name']), asText(p['service_attended'])].where((s) => s.isNotEmpty).join(' · ');
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(asText(p['full_name'], 'Member'), style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text('Pledge ${asText(p['pledge_no'], '-')} · ${asText(p['purpose'], 'Pledge')}', style: TextStyle(color: muted, fontSize: 13.5)),
                        if (meta.isNotEmpty) Text(meta, style: TextStyle(color: muted, fontSize: 12.5)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Pill.status(asText(p['status'], 'Pending')),
                ],
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(value: progress, minHeight: 7, borderRadius: BorderRadius.circular(4)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  Text('Paid ${ugx(paid)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text('of ${ugx(pledged)}', style: TextStyle(color: muted)),
                  Text('Balance ${ugx(p['balance'] ?? (pledged - paid))}', style: TextStyle(color: muted)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ paid this month */

class _PaidThisMonth extends StatefulWidget {
  const _PaidThisMonth({required this.api, required this.options, required this.filters});

  final ApiClient api;
  final Map<String, dynamic> options;
  final _Filters filters;

  @override
  State<_PaidThisMonth> createState() => _PaidThisMonthState();
}

class _PaidThisMonthState extends State<_PaidThisMonth> with AutomaticKeepAliveClientMixin {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  final _view = GlobalKey<RemoteViewState>();

  /// The only day this account may see, or null for top leaders, who can go through the months.
  String? _sunday;

  @override
  bool get wantKeepAlive => true;

  String get _monthKey => '${_month.year}-${_month.month.toString().padLeft(2, '0')}';

  void _shift(int months) {
    setState(() => _month = DateTime(_month.year, _month.month + months));
    _view.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Row(
            children: [
              if (_sunday == null) IconButton(icon: const Icon(Icons.chevron_left), tooltip: 'Previous month', onPressed: () => _shift(-1)),
              Expanded(
                child: Text(_sunday == null ? formatDate('$_monthKey-01', 'MMMM y') : formatDate(_sunday, 'EEEE, d MMMM y'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
              ),
              if (_sunday == null) IconButton(icon: const Icon(Icons.chevron_right), tooltip: 'Next month', onPressed: isCurrent ? null : () => _shift(1)),
            ],
          ),
        ),
        _FilterBar(options: widget.options, filters: widget.filters, memberOnly: true, onChanged: () => _view.currentState?.reload()),
        const SizedBox(height: 4),
        Expanded(
          child: RemoteView(
            key: _view,
            load: () async {
              final q = widget.filters.query();
              final data = await widget.api.get('pledge_payments', {'month': _monthKey, if (q['zone_id'] != null) 'zone_id': q['zone_id']!, if (q['service'] != null) 'service': q['service']!});
              final sunday = asText(data['sunday']);
              if (mounted) setState(() => _sunday = sunday.isEmpty ? null : sunday);
              return data;
            },
            builder: (context, data) {
              final items = List<Map<String, dynamic>>.from(data['items'] as List? ?? []);
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                children: [
                  BrandPanel(
                    child: Row(
                      children: [
                        const Icon(Icons.payments_outlined, color: Colors.white, size: 30),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Received · ${items.length} payment${items.length == 1 ? '' : 's'}', style: TextStyle(color: Colors.white.withValues(alpha: .85))),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(ugx(data['total']), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (items.isEmpty) EmptyNote(icon: Icons.event_busy, text: _sunday == null ? 'No pledge payments in this month.' : 'No pledge payments on this Sunday.'),
                  for (final pay in items)
                    Card(
                      child: ListTile(
                        title: Text(asText(pay['full_name'], 'Member')),
                        subtitle: Text('Pledge ${asText(pay['pledge_no'], '-')} · ${asText(pay['purpose'])}\n${formatDate(pay['paid_on'])} · ${asText(pay['method'])}'),
                        isThreeLine: true,
                        trailing: Text(ugx(pay['amount']), style: const TextStyle(fontWeight: FontWeight.w700)),
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PledgeDetailScreen(pledgeId: pay['pledge_id'] as int))),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/* ------------------------------------------------------------------ detail */

/// One pledge with its payments; staff with the pledge-payment tool can record a payment.
/// Pops with true when a payment was recorded.
class PledgeDetailScreen extends StatefulWidget {
  const PledgeDetailScreen({super.key, required this.pledgeId});

  final int pledgeId;

  @override
  State<PledgeDetailScreen> createState() => _PledgeDetailScreenState();
}

class _PledgeDetailScreenState extends State<PledgeDetailScreen> {
  final _view = GlobalKey<RemoteViewState>();
  bool _changed = false;

  Future<void> _pay(Map<String, dynamic> pledge) async {
    final api = context.read<Session>().api;
    final options = {
      'pledges': [pledge],
      'methods': const ['Cash', 'Mobile Money', 'Bank Transfer', 'Cheque', 'Other'],
    };
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CollectionForm(api: api, type: 'pledge_payment', options: options, pledge: pledge),
    );
    if (result != null && mounted) {
      _changed = true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Payment recorded. Receipt ${asText(result['receipt_no'])}')));
      _view.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    final canPay = context.watch<Session>().account.can('pledge_payment');
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Pledge')),
        body: RemoteView(
          key: _view,
          load: () => api.get('pledge_detail', {'id': '${widget.pledgeId}'}),
          builder: (context, data) {
            final p = asMap(data['item']);
            final payments = List<Map<String, dynamic>>.from(data['payments'] as List? ?? []);
            final pledged = asDouble(p['amount_pledged']);
            final paid = asDouble(p['amount_paid']);
            final open = ['Pending', 'Partial'].contains(asText(p['status']));
            final rows = {
              ('Pledge No', Icons.tag): p['pledge_no'],
              ('Member No', Icons.badge_outlined): p['member_no'],
              ('Phone', Icons.phone_outlined): p['phone'],
              ('Zone', Icons.map_outlined): p['zone_name'],
              ('Service', Icons.church_outlined): p['service_attended'],
              ('Pledged on', Icons.event_outlined): asText(p['pledge_date']).isEmpty ? null : formatDate(p['pledge_date']),
              ('Due', Icons.event_busy_outlined): asText(p['due_date']).isEmpty ? null : formatDate(p['due_date']),
              ('Notes', Icons.notes): p['notes'],
            }..removeWhere((_, v) => asText(v).isEmpty);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                BrandPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(asText(p['full_name'], 'Member'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                      Text(asText(p['purpose'], 'Pledge'), style: TextStyle(color: Colors.white.withValues(alpha: .85))),
                      const SizedBox(height: 14),
                      LinearProgressIndicator(
                        value: pledged <= 0 ? 0 : (paid / pledged).clamp(0.0, 1.0),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                        color: AppColors.gold,
                        backgroundColor: Colors.white24,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 18,
                        runSpacing: 6,
                        children: [
                          Text('Pledged ${ugx(pledged)}'),
                          Text('Paid ${ugx(paid)}'),
                          Text('Balance ${ugx(p['balance'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Pill.status(asText(p['status'], 'Pending')),
                    ],
                  ),
                ),
                if (canPay && open) ...[
                  const SizedBox(height: 8),
                  FilledButton.icon(key: const Key('recordPayment'), onPressed: () => _pay(p), icon: const Icon(Icons.payments_outlined), label: const Text('Record payment')),
                ],
                if (rows.isNotEmpty) ...[
                  const SectionTitle('Details'),
                  Card(
                    child: Column(
                      children: [for (final e in rows.entries) DetailRow(icon: e.key.$2, label: e.key.$1, value: asText(e.value))],
                    ),
                  ),
                ],
                SectionTitle('Payments (${payments.length})'),
                if (payments.isEmpty) const EmptyNote(icon: Icons.receipt_long_outlined, text: 'No payments recorded yet.'),
                for (final pay in payments)
                  Card(
                    child: ListTile(
                      leading: const IconBadge(Icons.receipt_long_outlined, size: 40),
                      title: Text(ugx(pay['amount']), style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text([formatDate(pay['paid_on']), asText(pay['method']), asText(pay['receipt_no'])].where((s) => s.isNotEmpty && s != '-').join(' · ')),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/* ------------------------------------------------------------------ new pledge */

/// New pledge, with the website's rules. Annual Pledge for the current year is selected by default.
class NewPledgeForm extends StatefulWidget {
  const NewPledgeForm({super.key, required this.api, required this.options});

  final ApiClient api;
  final Map<String, dynamic> options;

  @override
  State<NewPledgeForm> createState() => _NewPledgeFormState();
}

class _NewPledgeFormState extends State<NewPledgeForm> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  final _notes = TextEditingController();
  late final _year = TextEditingController(text: '${widget.options['current_year'] ?? DateTime.now().year}');
  final _date = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
  final _due = TextEditingController();
  Map<String, dynamic>? _member;
  late String _type = _types.contains('Annual') ? 'Annual' : (_types.isEmpty ? '' : _types.first);
  String? _projectId;
  String? _eventId;
  bool _saving = false;

  List<String> get _types => widget.options['types_ready'] == false ? const [] : List<String>.from(widget.options['types'] as List? ?? []);
  List<Map<String, dynamic>> _list(String key) => List<Map<String, dynamic>>.from(widget.options[key] as List? ?? []);

  @override
  void dispose() {
    for (final c in [_amount, _reason, _notes, _year, _date, _due]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(TextEditingController c) async {
    final picked = await showDatePicker(context: context, initialDate: DateTime.tryParse(c.text) ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (picked != null) setState(() => c.text = picked.toIso8601String().substring(0, 10));
  }

  @override
  Widget build(BuildContext context) {
    final members = _list('members');
    final projects = _list('projects');
    final events = _list('events');
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(child: Text('New pledge', style: Theme.of(context).textTheme.titleLarge)),
                  IconButton(icon: const Icon(Icons.close), tooltip: 'Close', onPressed: () => Navigator.pop(context)),
                ],
              ),
              const SizedBox(height: 12),
              PickerField(
                key: const Key('pledgeMember'),
                label: 'Member',
                pick: () => pickMember(context, members),
                display: memberLabel,
                onChanged: (m) => setState(() => _member = m),
                validator: (m) {
                  if (m == null) return 'Select a member';
                  if (asText(m['pledge_no']).isEmpty) return 'This member has no pledge number. Set it on the website first.';
                  return null;
                },
              ),
              if (_types.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  key: const Key('pledgeType'),
                  initialValue: _type,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Pledge for'),
                  items: [for (final t in _types) DropdownMenuItem(value: t, child: Text(t == 'Annual' ? 'Annual Pledge' : t))],
                  onChanged: (v) => setState(() => _type = v ?? _type),
                ),
                const SizedBox(height: 12),
              ],
              if (_type == 'Annual')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextFormField(
                    controller: _year,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Year'),
                    validator: (v) {
                      final y = int.tryParse(v ?? '') ?? 0;
                      return y < 2000 || y > 2100 ? 'Enter the year of the annual pledge' : null;
                    },
                  ),
                ),
              if (_type == 'Project') ...[
                DropdownButtonFormField<String>(
                  initialValue: _projectId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Project'),
                  items: [for (final p in projects) DropdownMenuItem(value: '${p['id']}', child: Text(asText(p['name'])))],
                  onChanged: (v) => setState(() => _projectId = v),
                  validator: (v) => v == null ? 'Select the project' : null,
                ),
                const SizedBox(height: 12),
              ],
              if (_type == 'Event') ...[
                DropdownButtonFormField<String>(
                  initialValue: _eventId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Event'),
                  items: [for (final e in events) DropdownMenuItem(value: '${e['id']}', child: Text('${asText(e['title'])} · ${formatDate(e['event_date'])}'))],
                  onChanged: (v) => setState(() => _eventId = v),
                  validator: (v) => v == null ? 'Select the event' : null,
                ),
                const SizedBox(height: 12),
              ],
              if (_type != 'Annual')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextFormField(
                    controller: _reason,
                    decoration: InputDecoration(
                      labelText: switch (_type) {
                        'Harvest Items' => 'Harvest items pledged',
                        'Other' || '' => 'What is the pledge for?',
                        _ => 'Reason (optional)',
                      },
                    ),
                    validator: (v) => (_type == 'Harvest Items' || _type == 'Other') && (v ?? '').trim().isEmpty ? 'Please fill this in' : null,
                  ),
                ),
              TextFormField(
                key: const Key('pledgeAmount'),
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount pledged', prefixText: 'UGX '),
                validator: (v) => (double.tryParse((v ?? '').replaceAll(',', '')) ?? 0) <= 0 ? 'Enter an amount greater than zero' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _date,
                      readOnly: true,
                      decoration: const InputDecoration(labelText: 'Pledge date', suffixIcon: Icon(Icons.calendar_today)),
                      onTap: () => _pickDate(_date),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _due,
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: 'Due date (optional)',
                        suffixIcon: _due.text.isEmpty ? const Icon(Icons.event) : IconButton(icon: const Icon(Icons.clear), tooltip: 'Clear due date', onPressed: () => setState(_due.clear)),
                      ),
                      onTap: () => _pickDate(_due),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Notes (optional)'),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('savePledge'),
                onPressed: _saving ? null : _submit,
                icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
                label: const Text('Save pledge'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final result = await widget.api.post('save_pledge', {
        'member_id': (_member!['id'] as num).toInt(),
        'pledge_type': _type,
        'pledge_year': int.tryParse(_year.text) ?? 0,
        'project_id': int.tryParse(_projectId ?? '') ?? 0,
        'event_id': int.tryParse(_eventId ?? '') ?? 0,
        'pledge_reason': _reason.text.trim(),
        'amount_pledged': double.tryParse(_amount.text.replaceAll(',', '')) ?? 0,
        'pledge_date': _date.text,
        'due_date': _due.text,
        'notes': _notes.text.trim(),
      });
      if (mounted) Navigator.pop(context, result);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
