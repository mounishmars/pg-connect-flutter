import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/api/api_client.dart';
import '../../core/api/data_providers.dart';
import '../../shared/widgets/async_view.dart';
import '../../shared/widgets/design_widgets.dart';
import '../owner/owner_inventory_screen.dart' show validAmount, validNonNegativeAmount;

Future<List<Json>> _list(Ref ref, String path) async {
  final data = (await ref.read(apiClientProvider).dio.get<List<dynamic>>(path)).data;
  if (data == null) throw const FormatException('Missing electricity billing data.');
  return data.map((item) => Map<String, dynamic>.from(item as Map)).toList();
}

final electricityPropertiesProvider = FutureProvider.autoDispose<List<Json>>((ref) => _list(ref, '/electricity/properties'));
final electricityInvitationsProvider = FutureProvider.autoDispose<List<Json>>((ref) => _list(ref, '/electricity/invitations'));
final myElectricityBillsProvider = FutureProvider.autoDispose<List<Json>>((ref) => _list(ref, '/electricity/my-bills'));
final electricityRoomsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, property) => _list(ref, '/electricity/properties/$property/rooms'));
final electricityBillsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, property) => _list(ref, '/electricity/properties/$property/bills'));
final electricityResidentsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, room) => _list(ref, '/electricity/rooms/$room/residents'));
final electricityStaffProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, property) => _list(ref, '/electricity/properties/$property/invitations'));
final electricityBillProvider = FutureProvider.autoDispose.family<Json, String>((ref, bill) async {
  final data = (await ref.read(apiClientProvider).dio.get<Json>('/electricity/bills/$bill')).data;
  if (data == null) throw const FormatException('Missing electricity bill.');
  return data;
});

String _date(DateTime value) => DateFormat('yyyy-MM-dd').format(value);
String _money(Object? value) => value is num ? value.toStringAsFixed(2) : '$value';

class ElectricityHome extends ConsumerStatefulWidget {
  const ElectricityHome({super.key});
  @override
  ConsumerState<ElectricityHome> createState() => _ElectricityHomeState();
}

class _ElectricityHomeState extends ConsumerState<ElectricityHome> {
  bool busy = false;
  Future<void> respond(String id, String action) async {
    setState(() => busy = true);
    try {
      await ref.read(apiClientProvider).dio.post<void>('/electricity/invitations/$id/$action');
      ref.invalidate(electricityInvitationsProvider);
      ref.invalidate(electricityPropertiesProvider);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiError(e))));
    } finally { if (mounted) setState(() => busy = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Electricity bills')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const EditorialHeading('Electricity bills', subtitle: 'Review your bills or manage bills for authorized properties.'),
      const SizedBox(height: 20),
      const Text('Invitations', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
      AsyncView<List<Json>>(value: ref.watch(electricityInvitationsProvider),
        retry: () => ref.invalidate(electricityInvitationsProvider),
        builder: (items) => Column(children: [
          if (items.isEmpty) const ListTile(title: Text('No invitations.')),
          for (final item in items) ListTile(
            title: Text('${item['propertyName']} · ${item['city']}'),
            subtitle: Text(item['status'] as String),
            trailing: item['status'] == 'PENDING' ? Wrap(spacing: 4, children: [
              TextButton(onPressed: busy ? null : () => respond(item['id'] as String, 'decline'), child: const Text('Decline')),
              FilledButton(onPressed: busy ? null : () => respond(item['id'] as String, 'accept'), child: const Text('Accept')),
            ]) : null),
        ])),
      const SizedBox(height: 20),
      const Text('Properties you manage', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
      AsyncView<List<Json>>(value: ref.watch(electricityPropertiesProvider),
        retry: () => ref.invalidate(electricityPropertiesProvider),
        builder: (items) => Column(children: [
          if (items.isEmpty) const ListTile(title: Text('No authorized properties.')),
          for (final property in items) ListTile(title: Text(property['name'] as String),
            subtitle: Text('${property['city']} · ${property['isOwner'] == true ? 'Owner' : 'Co-worker'}'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(
              builder: (_) => ElectricityPropertyScreen(property: property)))),
        ])),
      const SizedBox(height: 20),
      const Text('Your room bills', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
      AsyncView<List<Json>>(value: ref.watch(myElectricityBillsProvider),
        retry: () => ref.invalidate(myElectricityBillsProvider),
        builder: (items) => Column(children: [
          if (items.isEmpty) const ListTile(title: Text('No electricity bills yet.')),
          for (final bill in items) Card(child: ListTile(
            title: Text('${bill['propertyName']} · Room ${bill['roomName']}'),
            subtitle: Text('Month: ${bill['billingMonth']}\nRoom total: INR ${_money(bill['totalAmount'])}'
              '\nYour share: INR ${_money(bill['myShare'])} · Due ${bill['dueDate']}'
              '${bill['mode'] == 'METER' ? '\nMeter: ${bill['previousReading']} → ${bill['currentReading']} · Rate ${bill['unitRate']}' : ''}'
              '\n${bill['status'] ?? 'No payment due'}'),
            isThreeLine: true)),
        ])),
      const SizedBox(height: 12),
      const Text('Pay any outstanding share from the Invoices tab. Payments are currently test mode only.'),
    ]));
}

class ElectricityPropertyScreen extends ConsumerStatefulWidget {
  const ElectricityPropertyScreen({super.key, required this.property});
  final Json property;
  @override
  ConsumerState<ElectricityPropertyScreen> createState() => _ElectricityPropertyScreenState();
}

class _ElectricityPropertyScreenState extends ConsumerState<ElectricityPropertyScreen> {
  bool busy = false;
  String get propertyId => widget.property['id'] as String;

  Future<void> invite() async {
    final controller = TextEditingController();
    final phone = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('Invite co-worker'),
      content: TextField(controller: controller, keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'Existing user phone, including country code', hintText: '+919876543210')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialog, controller.text.trim()), child: const Text('Invite')),
      ]));
    controller.dispose();
    if (phone == null || !mounted) return;
    await change(() => ref.read(apiClientProvider).dio.post<void>(
      '/electricity/properties/$propertyId/invitations', data: {'phone': phone}));
  }

  Future<void> revoke(String id) async {
    final confirmed = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: const Text('Revoke access?'),
      content: const Text('This co-worker will no longer be able to manage electricity bills for this property.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Revoke')),
      ]));
    if (confirmed == true && mounted) {
      await change(() => ref.read(apiClientProvider).dio.post<void>(
        '/electricity/properties/$propertyId/invitations/$id/revoke'));
    }
  }

  Future<void> change(Future<Object?> Function() action) async {
    setState(() => busy = true);
    try {
      await action();
      ref.invalidate(electricityStaffProvider(propertyId));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiError(e))));
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> openForm(Json room, {Json? bill}) async {
    await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) =>
      ElectricityBillForm(propertyId: propertyId, room: room, existing: bill)));
    if (!mounted) return;
    ref.invalidate(electricityBillsProvider(propertyId));
    ref.invalidate(myElectricityBillsProvider);
  }

  Future<void> openBill(Json summary) async {
    try {
      final response = await ref.read(apiClientProvider).dio.get<Json>('/electricity/bills/${summary['id']}');
      final bill = response.data;
      if (bill == null) throw const FormatException('Missing electricity bill.');
      if (!mounted) return;
      await openForm({'id': bill['roomId'], 'name': bill['roomName']}, bill: bill);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiError(e))));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.property['name'] as String)),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const EditorialHeading('Room electricity', subtitle: 'Create or review one bill per room and month.'),
      const SizedBox(height: 16),
      const Text('Rooms', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
      AsyncView<List<Json>>(value: ref.watch(electricityRoomsProvider(propertyId)),
        retry: () => ref.invalidate(electricityRoomsProvider(propertyId)),
        builder: (rooms) => Column(children: [
          if (rooms.isEmpty) const ListTile(title: Text('No rooms available.')),
          for (final room in rooms) ListTile(title: Text('Room ${room['name']}'),
            trailing: OutlinedButton(onPressed: () => openForm(room), child: const Text('Add bill'))),
        ])),
      const SizedBox(height: 16),
      const Text('Published bills', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
      AsyncView<List<Json>>(value: ref.watch(electricityBillsProvider(propertyId)),
        retry: () => ref.invalidate(electricityBillsProvider(propertyId)),
        builder: (bills) => Column(children: [
          if (bills.isEmpty) const ListTile(title: Text('No electricity bills yet.')),
          for (final bill in bills) ListTile(
            title: Text('Room ${bill['roomName']} · ${bill['billingMonth']}'),
            subtitle: Text('INR ${_money(bill['totalAmount'])} · Due ${bill['dueDate']}'),
            trailing: const Icon(Icons.chevron_right), onTap: () => openBill(bill)),
        ])),
      if (widget.property['isOwner'] == true) ...[
        const SizedBox(height: 16),
        Row(children: [
          const Expanded(child: Text('Co-workers', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18))),
          TextButton(onPressed: busy ? null : invite, child: const Text('Invite')),
        ]),
        AsyncView<List<Json>>(value: ref.watch(electricityStaffProvider(propertyId)),
          retry: () => ref.invalidate(electricityStaffProvider(propertyId)),
          builder: (items) => Column(children: [
            if (items.isEmpty) const ListTile(title: Text('No co-worker invitations.')),
            for (final item in items) ListTile(title: Text('${item['name']} · ${item['phone']}'),
              subtitle: Text(item['status'] as String),
              trailing: ['PENDING', 'ACCEPTED'].contains(item['status'])
                ? TextButton(onPressed: busy ? null : () => revoke(item['id'] as String), child: const Text('Revoke')) : null),
          ])),
      ],
    ]));
}

class _OccupancyDates {
  _OccupancyDates({this.from, this.through});
  DateTime? from;
  DateTime? through;
}

class ElectricityBillForm extends ConsumerStatefulWidget {
  const ElectricityBillForm({super.key, required this.propertyId, required this.room, this.existing});
  final String propertyId;
  final Json room;
  final Json? existing;
  @override
  ConsumerState<ElectricityBillForm> createState() => _ElectricityBillFormState();
}

class _ElectricityBillFormState extends ConsumerState<ElectricityBillForm> {
  final form = GlobalKey<FormState>();
  late final TextEditingController total, previous, current, rate;
  final Map<String, _OccupancyDates> selected = {};
  final Map<String, TextEditingController> shares = {};
  Map<String, dynamic> suggestions = {};
  DateTime? month, due;
  String mode = 'MANUAL';
  bool busy = false, reviewed = false, previewed = false;
  String? error;
  Object? calculatedTotal;

  @override
  void initState() {
    super.initState();
    final old = widget.existing;
    mode = old?['mode'] as String? ?? 'MANUAL';
    total = TextEditingController(text: mode == 'MANUAL' && old != null ? old['totalAmount']?.toString() : null);
    previous = TextEditingController(text: old?['previousReading']?.toString());
    current = TextEditingController(text: old?['currentReading']?.toString());
    rate = TextEditingController(text: old?['unitRate']?.toString());
    month = old?['billingMonth'] is String ? DateTime.tryParse(old!['billingMonth'] as String) : null;
    due = old?['dueDate'] is String ? DateTime.tryParse(old!['dueDate'] as String) : null;
    for (final item in (old?['occupancies'] as List<dynamic>? ?? [])) {
      final row = Map<String, dynamic>.from(item as Map);
      selected[row['bookingId'] as String] = _OccupancyDates(
        from: DateTime.tryParse(row['from'] as String),
        through: DateTime.tryParse(row['through'] as String));
    }
  }

  @override
  void dispose() {
    total.dispose(); previous.dispose(); current.dispose(); rate.dispose();
    for (final controller in shares.values) { controller.dispose(); }
    super.dispose();
  }

  Future<DateTime?> pickDate(DateTime? current, {DateTime? first, DateTime? last}) {
    final now = DateTime.now();
    final minimum = first ?? DateTime(2020);
    final maximum = last ?? DateTime(now.year + 10, 12, 31);
    var initial = current ?? now;
    if (initial.isBefore(minimum)) initial = minimum;
    if (initial.isAfter(maximum)) initial = maximum;
    return showDatePicker(context: context, initialDate: initial, firstDate: minimum, lastDate: maximum);
  }

  Json? payload({required bool publishing}) {
    if (!form.currentState!.validate()) return null;
    if (month == null || due == null) {
      setState(() => error = 'Select the billing month and due date.');
      return null;
    }
    if (selected.isEmpty || selected.values.any((dates) => dates.from == null || dates.through == null)) {
      setState(() => error = 'Select all residents and enter actual occupancy start and end dates.');
      return null;
    }
    if (publishing && !reviewed) {
      setState(() => error = 'Confirm that the resident list and actual dates are complete.');
      return null;
    }
    return {
      'roomId': widget.room['id'],
      'billingMonth': _date(month!), 'dueDate': _date(due!), 'mode': mode,
      'totalAmount': mode == 'MANUAL' ? total.text.trim() : null,
      'previousReading': mode == 'METER' ? previous.text.trim() : null,
      'currentReading': mode == 'METER' ? current.text.trim() : null,
      'unitRate': mode == 'METER' ? rate.text.trim() : null,
      'occupancies': [
        for (final entry in selected.entries)
          {'bookingId': entry.key, 'from': _date(entry.value.from!), 'through': _date(entry.value.through!)},
      ],
      'shares': publishing ? {for (final entry in shares.entries) entry.key: entry.value.text.trim()} : null,
      'rosterConfirmed': publishing && reviewed,
      if (widget.existing != null) 'version': widget.existing!['version'],
    };
  }

  Future<void> calculate() async {
    final data = payload(publishing: false);
    if (data == null) return;
    setState(() { busy = true; error = null; });
    try {
      final response = (await ref.read(apiClientProvider).dio.post<Json>('/electricity/bills/preview', data: data)).data;
      if (response == null || response['suggestedShares'] is! Map) {
        throw const FormatException('Missing suggested shares.');
      }
      if (!mounted) return;
      final suggested = Map<String, dynamic>.from(response['suggestedShares'] as Map);
      final old = <String, Object?>{};
      for (final entry in (widget.existing?['shares'] as List<dynamic>? ?? [])) {
        final item = Map<String, dynamic>.from(entry as Map);
        old[item['residentId'] as String] = item['amount'];
      }
      for (final controller in shares.values) { controller.dispose(); }
      shares.clear();
      for (final entry in suggested.entries) {
        shares[entry.key] = TextEditingController(text: _money(old[entry.key] ?? entry.value));
      }
      if (mounted) {
        setState(() {
          previewed = true; calculatedTotal = response['totalAmount']; suggestions = suggested;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = apiError(e));
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> publish() async {
    final data = payload(publishing: true);
    if (data == null) return;
    setState(() { busy = true; error = null; });
    try {
      final dio = ref.read(apiClientProvider).dio;
      if (widget.existing == null) {
        await dio.post<Json>('/electricity/bills', data: data);
      } else {
        await dio.put<Json>('/electricity/bills/${widget.existing!['id']}', data: data);
      }
      ref.invalidate(electricityBillsProvider(widget.propertyId));
      ref.invalidate(myElectricityBillsProvider);
      ref.invalidate(invoicesProvider);
      ref.invalidate(ownerInvoicesProvider);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = '${apiError(e)} Check the bill list before retrying.');
    } finally { if (mounted) setState(() => busy = false); }
  }

  @override
  Widget build(BuildContext context) {
    final roomId = widget.room['id'] as String;
    return Scaffold(
      appBar: AppBar(title: Text('${widget.existing == null ? 'Add' : 'Review'} electricity bill')),
      body: AsyncView<List<Json>>(value: ref.watch(electricityResidentsProvider(roomId)),
        retry: () => ref.invalidate(electricityResidentsProvider(roomId)),
        builder: (residents) => Form(key: form, child: ListView(padding: const EdgeInsets.all(16), children: [
          EditorialHeading('Room ${widget.room['name']}', subtitle: 'Enter the monthly bill and actual occupancy dates.'),
          if (widget.existing != null) ...[
            const SizedBox(height: 12),
            const Text('Published bill. Editing is blocked after a payment or payment session.'),
            for (final item in (widget.existing!['shares'] as List<dynamic>))
              Text('${item['name']}: INR ${_money(item['amount'])} · ${item['status'] ?? 'No payment due'}'),
          ],
          const SizedBox(height: 16),
          OutlinedButton(onPressed: busy || previewed || widget.existing != null ? null : () async {
            final picked = await pickDate(month);
            if (picked != null && mounted) {
              setState(() {
                month = DateTime(picked.year, picked.month);
                selected.clear(); reviewed = false;
              });
            }
          }, child: Text(month == null ? 'Select billing month' : 'Billing month: ${DateFormat('MMMM yyyy').format(month!)}')),
          OutlinedButton(onPressed: busy || previewed ? null : () async {
            final picked = await pickDate(due);
            if (picked != null && mounted) setState(() => due = picked);
          }, child: Text(due == null ? 'Select due date' : 'Due ${_date(due!)}')),
          DropdownButtonFormField<String>(initialValue: mode,
            decoration: const InputDecoration(labelText: 'Bill input'),
            items: const [DropdownMenuItem(value: 'MANUAL', child: Text('Enter total')),
              DropdownMenuItem(value: 'METER', child: Text('Meter readings and rate'))],
            onChanged: busy || previewed ? null : (value) => setState(() => mode = value!)),
          if (mode == 'MANUAL')
            TextFormField(controller: total, enabled: !busy && !previewed,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Room total (INR)'), validator: validAmount)
          else ...[
            TextFormField(controller: previous, enabled: !busy && !previewed,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Previous reading'), validator: _meterValue),
            TextFormField(controller: current, enabled: !busy && !previewed,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Current reading'), validator: _meterValue),
            TextFormField(controller: rate, enabled: !busy && !previewed,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Rate per unit (INR)'), validator: _meterValue),
          ],
          const SizedBox(height: 20),
          const Text('Actual residents', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          const Text('Select every resident who stayed during the month, including walk-ins. '
            'Unlinked walk-ins block publication; account linking is not yet available.'),
          if (residents.isEmpty) const Text('No eligible bookings for this room.'),
          for (final resident in residents) ...[
            CheckboxListTile(
              value: selected.containsKey(resident['id']),
              onChanged: busy || previewed || month == null ? null : (checked) => setState(() {
                if (checked == true) {
                  selected[resident['id'] as String] = _OccupancyDates();
                } else {
                  selected.remove(resident['id']);
                }
                reviewed = false;
              }),
              title: Text('${resident['name']} · Bed ${resident['bedLabel']}'),
              subtitle: Text('${resident['status']}${resident['residentId'] == null ? ' · Unlinked walk-in' : ''}')),
            if (selected.containsKey(resident['id'])) ...[
              Wrap(spacing: 8, children: [
                for (final start in [true, false]) OutlinedButton(
                  onPressed: busy || previewed || month == null ? null : () async {
                    final dates = selected[resident['id']]!;
                    final picked = await pickDate(start ? dates.from : dates.through, first: month,
                      last: DateTime(month!.year, month!.month + 1, 0));
                    if (picked != null && mounted) {
                      setState(() {
                        if (start) { dates.from = picked; } else { dates.through = picked; }
                        reviewed = false;
                      });
                    }
                  },
                  child: Text(start
                    ? 'From: ${selected[resident['id']]!.from == null ? 'select' : _date(selected[resident['id']]!.from!)}'
                    : 'Through: ${selected[resident['id']]!.through == null ? 'select' : _date(selected[resident['id']]!.through!)}')),
              ]),
            ],
          ],
          const SizedBox(height: 16),
          if (!previewed)
            FilledButton(onPressed: busy ? null : calculate, child: const Text('Calculate suggested shares'))
          else ...[
            Text('Room total: INR ${_money(calculatedTotal)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const Text('Review or change each share. Shares must add up to the room total.'),
            for (final entry in shares.entries)
              TextFormField(controller: entry.value, enabled: !busy,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: '${_residentName(residents, entry.key)} share (INR)',
                  helperText: 'Suggested: INR ${_money(suggestions[entry.key])}'),
                validator: validNonNegativeAmount),
            CheckboxListTile(value: reviewed, onChanged: busy ? null : (value) => setState(() => reviewed = value ?? false),
              title: const Text('I included every actual resident and confirmed their occupancy dates.')),
            Wrap(spacing: 8, children: [
              OutlinedButton(onPressed: busy ? null : () => setState(() {
                previewed = false; reviewed = false; error = null;
              }), child: const Text('Edit inputs')),
              FilledButton(onPressed: busy ? null : publish,
                child: Text(widget.existing == null ? 'Publish bill' : 'Save correction')),
            ]),
          ],
          if (busy) const LinearProgressIndicator(),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 12),
            child: Text(error!, style: const TextStyle(color: Colors.red))),
        ]))),
    );
  }

  String _residentName(List<Json> residents, String id) {
    for (final resident in residents) {
      if (resident['residentId'] == id) return '${resident['name']}';
    }
    return 'Resident';
  }

  String? _meterValue(String? value) {
    if (!RegExp(r'^\d{1,11}(\.\d{1,3})?$').hasMatch(value?.trim() ?? '')) {
      return 'Enter a number with up to 3 decimal places.';
    }
    return null;
  }
}
