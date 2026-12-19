import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/format.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/pickers.dart';
import '../widgets/remote_view.dart';
import '../widgets/ui.dart';
import 'home_shell.dart';
import 'staff_pledges_screen.dart';

/// Collection tools, with their label and icon.
const collectionTools = <String, (String, IconData)>{
  'offertory': ('Record offertory', Icons.volunteer_activism_outlined),
  'tithe': ('Record tithe', Icons.percent),
  'thanksgiving': ('Record thanksgiving', Icons.celebration_outlined),
  'pledge_payment': ('Record pledge payment', Icons.handshake_outlined),
  'contribution': ('Record contribution', Icons.savings_outlined),
  'good_samaritan': ('Record Good Samaritan', Icons.favorite_border),
};

/// Staff and leaders' work: pledge management and the collections their website permissions allow.
class WorkScreen extends StatefulWidget {
  const WorkScreen({super.key, this.embedded = true});

  /// True inside the bottom navigation (shows the menu button); false when pushed from the menu.
  final bool embedded;

  @override
  State<WorkScreen> createState() => _WorkScreenState();
}

class _WorkScreenState extends State<WorkScreen> {
  final _view = GlobalKey<RemoteViewState>();

  @override
  Widget build(BuildContext context) {
    final session = context.read<Session>();
    return Scaffold(
      appBar: AppBar(leading: widget.embedded ? const MenuButton() : null, title: const Text('Church work')),
      body: RemoteView(
        key: _view,
        load: () async {
          final data = await session.api.get('role_tools');
          return data;
        },
        builder: (context, data) {
          final tools = List<String>.from(data['items'] as List? ?? []).where(collectionTools.containsKey).toList();
          final canPledges = context.watch<Session>().account.canManagePledges;
          if (tools.isEmpty && !canPledges) {
            return const MessageView(
              icon: Icons.admin_panel_settings_outlined,
              message: 'No church work is assigned to your account yet. Ask a church administrator to give you the right permission on the website (Users > Permissions).',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              if (canPledges) ...[
                const SectionTitle('Pledges'),
                Card(
                  child: Column(
                    children: [
                      _ToolTile(
                        key: const Key('openPledges'),
                        icon: Icons.handshake_outlined,
                        title: 'Manage pledges',
                        subtitle: 'Search by pledge number, filter by zone and service, see totals',
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffPledgesScreen())),
                      ),
                      const Divider(indent: 16, endIndent: 16),
                      _ToolTile(icon: Icons.add_task, title: 'Record a new pledge', subtitle: 'Annual Pledge is selected for you', onTap: () => openNewPledge(context)),
                      const Divider(indent: 16, endIndent: 16),
                      _ToolTile(
                        icon: Icons.calendar_month_outlined,
                        title: 'Paid this month',
                        subtitle: 'Pledge payments received, by month',
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffPledgesScreen(initialTab: 1))),
                      ),
                    ],
                  ),
                ),
              ],
              if (tools.isNotEmpty) ...[
                const SectionTitle('Record collections'),
                Card(
                  child: Column(
                    children: [
                      for (final (i, type) in tools.indexed) ...[
                        if (i > 0) const Divider(indent: 16, endIndent: 16),
                        _ToolTile(key: Key('tool-$type'), icon: collectionTools[type]!.$2, title: collectionTools[type]!.$1, onTap: () => _record(type, data)),
                      ],
                    ],
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
                child: Text('What you see here follows the permissions on your church website account.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _record(String type, Map<String, dynamic> data) async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CollectionForm(api: context.read<Session>().api, type: type, options: data),
    );
    if (result != null && mounted) {
      final receipt = asText(result['receipt_no']);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(receipt.isEmpty ? 'Collection recorded.' : 'Collection recorded. Receipt $receipt')));
      _view.currentState?.reload();
    }
  }
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({super.key, required this.icon, required this.title, this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      ListTile(leading: IconBadge(icon, size: 40), title: Text(title), subtitle: subtitle == null ? null : Text(subtitle!), trailing: const Icon(Icons.chevron_right), onTap: onTap);
}

String memberLabel(Map<String, dynamic> m) {
  final no = [asText(m['member_no']), if (asText(m['pledge_no']).isNotEmpty) 'Pledge ${m['pledge_no']}'].where((s) => s.isNotEmpty).join(' · ');
  return no.isEmpty ? asText(m['full_name'], 'Member') : '${asText(m['full_name'], 'Member')} · $no';
}

Future<Map<String, dynamic>?> pickMember(BuildContext context, List<Map<String, dynamic>> members, {bool allowNone = false}) {
  return showSearchPicker(
    context,
    title: 'Choose member',
    hint: 'Name, member no or pledge no',
    items: members,
    searchFields: const ['full_name', 'member_no', 'pledge_no'],
    label: (m) => m['id'] == 0 ? 'General / not listed' : asText(m['full_name'], 'Member'),
    subtitle: (m) => [asText(m['member_no']), if (asText(m['pledge_no']).isNotEmpty) 'Pledge ${m['pledge_no']}'].where((s) => s.isNotEmpty).join(' · '),
    noneOption: allowNone ? const {'id': 0, 'full_name': 'General / not listed'} : null,
  );
}

String pledgeLabel(Map<String, dynamic> p) => '${asText(p['pledge_no'])} · ${asText(p['full_name'], 'Member')} · ${asText(p['purpose'], asText(p['pledge_reason'], 'Pledge'))}';

Future<Map<String, dynamic>?> pickPledge(BuildContext context, List<Map<String, dynamic>> pledges) {
  return showSearchPicker(
    context,
    title: 'Choose pledge',
    hint: 'Pledge no, name or purpose',
    items: pledges,
    searchFields: const ['pledge_no', 'full_name', 'member_no', 'purpose', 'pledge_reason'],
    label: (p) => '${asText(p['pledge_no'])} · ${asText(p['full_name'], 'Member')}',
    subtitle: (p) => '${asText(p['purpose'], asText(p['pledge_reason'], 'Pledge'))} · Balance ${ugx(asDouble(p['amount_pledged']) - asDouble(p['amount_paid']))}',
  );
}

/// Form for one collection type. Pops with the server's reply when saved.
class CollectionForm extends StatefulWidget {
  const CollectionForm({super.key, required this.api, required this.type, required this.options, this.pledge});

  final ApiClient api;
  final String type;
  final Map<String, dynamic> options;

  /// Preselected pledge for a pledge payment.
  final Map<String, dynamic>? pledge;

  @override
  State<CollectionForm> createState() => _CollectionFormState();
}

class _CollectionFormState extends State<CollectionForm> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _envelope = TextEditingController();
  final _loose = TextEditingController();
  final _extra = TextEditingController();
  final _notes = TextEditingController();
  final _reason = TextEditingController();
  final _item = TextEditingController();
  final _giver = TextEditingController();
  final _date = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
  String _method = 'Cash';
  late String _service = _services.first;
  Map<String, dynamic>? _member;
  late Map<String, dynamic>? _pledge = widget.pledge;
  String? _projectId;
  late String? _countedBy = _names.nameOf(asText(widget.options['me']));
  String? _witnessedBy;
  bool _saving = false;

  List<Map<String, dynamic>> _list(String key) => List<Map<String, dynamic>>.from(widget.options[key] as List? ?? []);
  List<Map<String, dynamic>> get _members => _list('members');
  List<Map<String, dynamic>> get _projects => _list('projects');
  List<Map<String, dynamic>> get _pledges => _list('pledges');
  /// Records that give the real name behind a pledge or member number.
  late final PeopleNames _names = PeopleNames([..._members, ..._pledges]);
  late final List<Map<String, dynamic>> _users = _names.namedUsers(_list('users'));
  List<String> get _services {
    final s = List<String>.from(widget.options['services'] as List? ?? []);
    return s.isEmpty ? const ['Sunday Service', 'Wednesday Bible Study', 'Friday Prayer', 'Special Service', 'Revival', 'Other'] : s;
  }

  List<String> get _methods {
    final m = List<String>.from(widget.options['methods'] as List? ?? []);
    return m.isEmpty ? const ['Cash', 'Mobile Money', 'Bank Transfer', 'Cheque', 'Other'] : m;
  }

  bool get _isOffertory => widget.type == 'offertory';

  @override
  void dispose() {
    for (final c in [_amount, _envelope, _loose, _extra, _notes, _reason, _item, _giver, _date]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _required(String? value) => (value == null || value.trim().isEmpty) ? 'Required' : null;

  Widget _moneyField(String label, TextEditingController controller, {bool required = true, Key? key}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      key: key,
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, prefixText: 'UGX '),
      // Keeps the offertory total up to date.
      onChanged: _isOffertory ? (_) => setState(() {}) : null,
      validator: required
          ? (v) {
              if (_required(v) != null) return 'Enter an amount';
              if ((double.tryParse(v!.replaceAll(',', '')) ?? 0) <= 0) return 'Amount must be greater than zero';
              return null;
            }
          : null,
    ),
  );

  double _money(TextEditingController c) => double.tryParse(c.text.replaceAll(',', '').trim()) ?? 0;

  Widget _memberField({bool required = false}) => PickerField(
    key: const Key('memberPicker'),
    label: required ? 'Member' : 'Member (optional)',
    pick: () => pickMember(context, _members, allowNone: !required),
    display: (m) => m['id'] == 0 ? 'General / not listed' : memberLabel(m),
    onChanged: (m) => setState(() => _member = m),
    validator: required ? (m) => m == null || m['id'] == 0 ? 'Select a member' : null : null,
  );

  /// Counted By / Witnessed By: a website user, chosen by name.
  Widget _userField(String label, String? value, ValueChanged<String?> onChanged, {Key? key}) {
    final users = _users;
    if (users.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: key,
          initialValue: value,
          decoration: InputDecoration(labelText: label),
          onChanged: onChanged,
        ),
      );
    }
    return PickerField(
      key: key,
      label: label,
      icon: Icons.badge_outlined,
      placeholder: 'Choose a name',
      initialValue: value == null ? null : {'full_name': value},
      pick: () => showSearchPicker(context, title: label, hint: 'Search by name', items: users, label: (u) => asText(u['full_name'])),
      display: (u) => asText(u['full_name']),
      onChanged: (u) => onChanged(u == null ? null : asText(u['full_name'])),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = collectionTools[widget.type]?.$1 ?? 'Record collection';
    final offertoryTotal = _money(_envelope) + _money(_loose) + _money(_extra);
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
                  Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
                  IconButton(icon: const Icon(Icons.close), tooltip: 'Close', onPressed: () => Navigator.pop(context)),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _date,
                readOnly: true,
                decoration: const InputDecoration(labelText: 'Date', suffixIcon: Icon(Icons.calendar_today)),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: DateTime.tryParse(_date.text) ?? DateTime.now(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null) _date.text = picked.toIso8601String().substring(0, 10);
                },
              ),
              const SizedBox(height: 12),
              if (_isOffertory) ...[
                DropdownButtonFormField<String>(
                  initialValue: _service,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Service'),
                  items: _services.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                  onChanged: (v) => setState(() => _service = v ?? _service),
                ),
                const SizedBox(height: 12),
                _moneyField('Envelope collection', _envelope, required: false, key: const Key('envelope')),
                _moneyField('Loose offering', _loose, required: false, key: const Key('loose')),
                _moneyField('Other / additional', _extra, required: false),
                _userField('Counted by', _countedBy, (v) => _countedBy = v, key: const Key('countedBy')),
                _userField('Witnessed by', _witnessedBy, (v) => _witnessedBy = v, key: const Key('witnessedBy')),
                if (offertoryTotal > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Total ${ugx(offertoryTotal)}',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.purple),
                    ),
                  ),
              ] else if (widget.type == 'pledge_payment') ...[
                PickerField(
                  key: const Key('pledgePicker'),
                  label: 'Pledge',
                  icon: Icons.handshake_outlined,
                  initialValue: _pledge,
                  pick: () => pickPledge(context, _pledges),
                  display: (p) => '${pledgeLabel(p)}\nBalance ${ugx(asDouble(p['amount_pledged']) - asDouble(p['amount_paid']))}',
                  onChanged: (p) => setState(() => _pledge = p),
                  validator: (p) => p == null ? 'Select a pledge' : null,
                ),
                _moneyField('Payment amount', _amount, key: const Key('amount')),
              ] else ...[
                _moneyField('Amount', _amount, key: const Key('amount')),
                if (widget.type == 'tithe' || widget.type == 'good_samaritan') _memberField(),
                if (widget.type == 'thanksgiving') ...[
                  _memberField(),
                  TextFormField(
                    controller: _giver,
                    decoration: const InputDecoration(labelText: 'Giver name (if not a listed member)'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _reason,
                    decoration: const InputDecoration(labelText: 'Thanksgiving reason'),
                    validator: _required,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _item,
                    decoration: const InputDecoration(labelText: 'Item description (optional)'),
                  ),
                  const SizedBox(height: 12),
                ],
                if (widget.type == 'contribution') ...[
                  _memberField(required: true),
                  DropdownButtonFormField<String>(
                    initialValue: _projectId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Project'),
                    items: _projects.map((p) => DropdownMenuItem(value: '${p['id']}', child: Text(asText(p['name'])))).toList(),
                    onChanged: (v) => setState(() => _projectId = v),
                    validator: (v) => v == null ? 'Select a project' : null,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
              if (!_isOffertory) ...[
                DropdownButtonFormField<String>(
                  initialValue: _method,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Payment method'),
                  items: _methods.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                  onChanged: (v) => setState(() => _method = v ?? _method),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _notes,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Notes (optional)'),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('saveCollection'),
                onPressed: _saving ? null : _submit,
                icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
                label: const Text('Save'),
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
    final amount = _isOffertory ? _money(_envelope) + _money(_loose) + _money(_extra) : _money(_amount);
    if (_isOffertory && amount <= 0) {
      messenger.showSnackBar(const SnackBar(content: Text('Enter at least one offertory amount.')));
      return;
    }
    final body = <String, dynamic>{'type': widget.type, 'amount': amount, 'date': _date.text, 'method': _method, 'notes': _notes.text};
    final memberId = (_member?['id'] as num?)?.toInt() ?? 0;
    if (memberId > 0) body['member_id'] = memberId;
    if (_isOffertory) {
      body.addAll({
        'envelope_total': _money(_envelope),
        'loose_total': _money(_loose),
        'extra': _money(_extra),
        'service_type': _service,
        'counted_by': _countedBy ?? '',
        'witnessed_by': _witnessedBy ?? '',
      });
    }
    if (widget.type == 'tithe') {
      body['period_month'] = int.parse(_date.text.substring(5, 7));
      body['period_year'] = int.parse(_date.text.substring(0, 4));
    }
    if (widget.type == 'thanksgiving') body.addAll({'giver_name': _giver.text, 'reason': _reason.text, 'item_description': _item.text});
    if (widget.type == 'contribution') body['project_id'] = int.parse(_projectId!);
    if (widget.type == 'pledge_payment') body['pledge_id'] = (_pledge!['id'] as num).toInt();
    setState(() => _saving = true);
    try {
      final result = await widget.api.post('record_collection', body);
      if (mounted) Navigator.pop(context, result);
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
