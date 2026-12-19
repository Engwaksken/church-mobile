import 'package:material_ui/material_ui.dart';

import '../core/format.dart';

/// Pledge number key for comparing, like the website: lower-case letters and digits, leading zeros
/// dropped ("P-007" -> "p7").
String pledgeKey(String value) {
  final k = value.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  return k.replaceAllMapped(RegExp(r'\d+'), (m) {
    final t = m[0]!.replaceFirst(RegExp('^0+'), '');
    return t.isEmpty ? '0' : t;
  });
}

/// True when [query] looks like a pledge number ("12", "P-012", "p 12").
bool looksLikePledgeNo(String query) => RegExp(r'^[a-z]{0,4}[-/ ]?\d+$', caseSensitive: false).hasMatch(query.trim());

/// Whether a record with [pledgeNo] is the pledge number searched for: "12" finds "P-012";
/// "P-12" only finds numbers with the same prefix.
bool pledgeNoMatches(String query, String pledgeNo) {
  if (pledgeNo.trim().isEmpty) return false;
  final q = pledgeKey(query);
  if (pledgeKey(pledgeNo) == q) return true;
  final queryHasPrefix = RegExp('[a-z]').hasMatch(q);
  return !queryHasPrefix && pledgeKey(pledgeNo.replaceAll(RegExp(r'\D'), '')) == pledgeKey(query.replaceAll(RegExp(r'\D'), ''));
}

/// Filters [items] by [query]: an exact pledge number match when the query looks like one and something
/// matches, otherwise any of [fields] containing the text.
List<Map<String, dynamic>> searchRecords(List<Map<String, dynamic>> items, String query, List<String> fields, {String pledgeField = 'pledge_no'}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return items;
  if (looksLikePledgeNo(q)) {
    final exact = items.where((i) => pledgeNoMatches(q, asText(i[pledgeField]))).toList();
    if (exact.isNotEmpty) return exact;
  }
  return items.where((i) => fields.any((f) => asText(i[f]).toLowerCase().contains(q))).toList();
}

/// True when [name] is a pledge or member number ("382", "P-012", "MEM-0043", "- No 489") rather than a person's name.
bool looksLikeRecordNo(String name) =>
    RegExp(r'^(?:[a-z]{0,3}[-/]?|[a-z]{4,8}[-/])\d+(?:[-/]\d+)*$', caseSensitive: false).hasMatch(name.replaceAll(RegExp(r'\s|^[^a-z0-9]+', caseSensitive: false), ''));

/// Finds the real names of website users. Some logins have a pledge or member number saved as their
/// name; the real name then comes from the one person with that number. The people are indexed once, as
/// a church can have hundreds of logins and over a thousand member and pledge records.
class PeopleNames {
  PeopleNames(Iterable<Map<String, dynamic>> people) {
    for (final p in people) {
      final name = asText(p['full_name']);
      if (name.isEmpty || looksLikeRecordNo(name)) continue;
      final pledgeNo = asText(p['pledge_no']);
      if (pledgeNo.isNotEmpty) {
        _add(_byPledge, pledgeKey(pledgeNo), name);
        _add(_byPledgeDigits, pledgeKey(pledgeNo.replaceAll(RegExp(r'\D'), '')), name);
      }
      _add(_byMember, pledgeKey(asText(p['member_no'])), name);
    }
  }

  final _byPledge = <String, Set<String>>{};
  final _byPledgeDigits = <String, Set<String>>{};
  final _byMember = <String, Set<String>>{};

  static void _add(Map<String, Set<String>> index, String key, String name) {
    if (key.isNotEmpty) (index[key] ??= {}).add(name);
  }

  /// The name to show for [name]; null when it is a number that nobody, or more than one person, has.
  String? nameOf(String name) {
    final text = name.trim();
    if (text.isEmpty) return null;
    if (!looksLikeRecordNo(text)) return text;
    final key = pledgeKey(text);
    // Digits alone also find a prefixed pledge number: "12" finds "P-012".
    final names = _byPledge[key] ?? _byPledgeDigits[key] ?? _byMember[key];
    return names != null && names.length == 1 ? names.first : null;
  }

  /// [users] with their real names, sorted, without repeats or people whose name is not known.
  List<Map<String, dynamic>> namedUsers(List<Map<String, dynamic>> users) {
    final byName = <String, Map<String, dynamic>>{};
    for (final u in users) {
      final name = nameOf(asText(u['full_name']));
      if (name != null) byName.putIfAbsent(name.toLowerCase(), () => {...u, 'full_name': name});
    }
    final keys = byName.keys.toList()..sort();
    return [for (final k in keys) byName[k]!];
  }
}

/// Opens a full-height searchable list and returns the chosen record, or null.
Future<Map<String, dynamic>?> showSearchPicker(
  BuildContext context, {
  required String title,
  required List<Map<String, dynamic>> items,
  required String Function(Map<String, dynamic>) label,
  String Function(Map<String, dynamic>)? subtitle,
  List<String> searchFields = const ['full_name'],
  String hint = 'Search',
  Map<String, dynamic>? noneOption,
}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _SearchSheet(title: title, items: items, label: label, subtitle: subtitle, searchFields: searchFields, hint: hint, noneOption: noneOption),
  );
}

class _SearchSheet extends StatefulWidget {
  const _SearchSheet({required this.title, required this.items, required this.label, required this.subtitle, required this.searchFields, required this.hint, required this.noneOption});

  final String title;
  final List<Map<String, dynamic>> items;
  final String Function(Map<String, dynamic>) label;
  final String Function(Map<String, dynamic>)? subtitle;
  final List<String> searchFields;
  final String hint;
  final Map<String, dynamic>? noneOption;

  @override
  State<_SearchSheet> createState() => _SearchSheetState();
}

class _SearchSheetState extends State<_SearchSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final results = searchRecords(widget.items, _query, widget.searchFields);
    final shown = results.take(200).toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .85,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
              child: Row(
                children: [
                  Expanded(child: Text(widget.title, style: Theme.of(context).textTheme.titleLarge)),
                  IconButton(icon: const Icon(Icons.close), tooltip: 'Close', onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                key: const Key('pickerSearch'),
                autofocus: true,
                decoration: InputDecoration(hintText: widget.hint, prefixIcon: const Icon(Icons.search)),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if (widget.noneOption != null && _query.isEmpty)
                    ListTile(leading: const Icon(Icons.person_off_outlined), title: Text(widget.label(widget.noneOption!)), onTap: () => Navigator.pop(context, widget.noneOption)),
                  if (shown.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('Nothing matches your search.')),
                    ),
                  for (final item in shown)
                    ListTile(title: Text(widget.label(item)), subtitle: widget.subtitle == null ? null : Text(widget.subtitle!(item)), onTap: () => Navigator.pop(context, item)),
                  if (results.length > shown.length)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('Showing ${shown.length} of ${results.length}. Type more to narrow the list.', textAlign: TextAlign.center),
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

/// A form field that opens [showSearchPicker] and shows the chosen record.
class PickerField extends FormField<Map<String, dynamic>> {
  PickerField({
    super.key,
    required String label,
    required Future<Map<String, dynamic>?> Function() pick,
    required String Function(Map<String, dynamic>) display,
    super.initialValue,
    ValueChanged<Map<String, dynamic>?>? onChanged,
    super.validator,
    IconData icon = Icons.person_search_outlined,
    String placeholder = 'Tap to choose',
  }) : super(
         builder: (state) {
           final value = state.value;
           return Padding(
             padding: const EdgeInsets.only(bottom: 12),
             child: InkWell(
               borderRadius: BorderRadius.circular(14),
               onTap: () async {
                 final chosen = await pick();
                 if (chosen != null) {
                   state.didChange(chosen);
                   onChanged?.call(chosen);
                 }
               },
               child: InputDecorator(
                 isEmpty: false,
                 decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), suffixIcon: const Icon(Icons.arrow_drop_down), errorText: state.errorText),
                 child: Text(value == null ? placeholder : display(value), maxLines: 2, overflow: TextOverflow.ellipsis),
               ),
             ),
           );
         },
       );
}
