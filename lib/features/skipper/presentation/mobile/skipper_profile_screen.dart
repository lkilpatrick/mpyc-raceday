import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_domain/data.dart';

import '../../../../core/backend_providers.dart';
import '../../../../core/race_day_providers.dart';

import '../../../auth/data/auth_providers.dart';

/// Skipper profile setup — boat + name from fleet table.
class SkipperProfileScreen extends ConsumerStatefulWidget {
  const SkipperProfileScreen({super.key});

  @override
  ConsumerState<SkipperProfileScreen> createState() =>
      _SkipperProfileScreenState();
}

class _SkipperProfileScreenState extends ConsumerState<SkipperProfileScreen> {
  final _nameCtrl = TextEditingController();
  String? _selectedBoatId;
  String? _selectedBoatLabel;
  String? _selectedSailNumber;
  bool _saving = false;
  bool _loaded = false;
  bool _namePrefilled = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _loadExisting(WidgetRef ref) {
    final member = ref.watch(currentUserProvider).value;
    if (!_namePrefilled && member != null && _nameCtrl.text.isEmpty) {
      _nameCtrl.text = member.displayName;
      _namePrefilled = true;
    }
    if (_loaded) return;
    _loaded = true;
    final clubId = ref.read(currentClubIdProvider);
    if (clubId == null) return;
    ref.read(profileRepositoryProvider).watchMyProfile(clubId).first.then((p) {
      if (p != null && mounted) {
        setState(() {
          if (p.displayName.isNotEmpty) {
            _nameCtrl.text = p.displayName;
            _namePrefilled = true;
          }
          _selectedBoatId = p.boatId;
          _selectedBoatLabel = p.boatLabel;
          _selectedSailNumber = p.sailNumber;
        });
      }
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    _loadExisting(ref);

    return Scaffold(
      appBar: AppBar(title: const Text('Skipper Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Set up your skipper profile',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(
              'Select the boat you skipper. This is used for check-in and results.',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
          const SizedBox(height: 20),

          // Name
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(
              labelText: 'Your Name',
              prefixIcon: Icon(Icons.person),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),

          // Boat selector from fleet
          const Text('Your Boat',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
          const SizedBox(height: 6),
          _FleetBoatSelector(
            selectedId: _selectedBoatId,
            selectedLabel: _selectedBoatLabel,
            onSelected: (id, label, sail) {
              setState(() {
                _selectedBoatId = id;
                _selectedBoatLabel = label;
                _selectedSailNumber = sail;
              });
            },
          ),
          const SizedBox(height: 24),

          // Save
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save),
              label: Text(_saving ? 'Saving...' : 'Save Profile',
                  style: const TextStyle(fontSize: 16)),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.teal,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter your name')),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      final uid = ref.read(currentUidProvider);
      final clubId = ref.read(currentClubIdProvider);
      if (uid == null || clubId == null) throw Exception('Not logged in');

      await ref.read(profileRepositoryProvider).saveMyProfile(
            UserProfile(
              clubId: clubId,
              userId: uid,
              displayName: _nameCtrl.text.trim(),
              appRole: 'skipper',
              boatId: _selectedBoatId,
              boatLabel: _selectedBoatLabel,
              sailNumber: _selectedSailNumber,
            ),
          );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Skipper profile saved')),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Save failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

/// Boat selector from the fleet (boats collection).
class _FleetBoatSelector extends ConsumerWidget {
  const _FleetBoatSelector({
    required this.selectedId,
    required this.selectedLabel,
    required this.onSelected,
  });

  final String? selectedId;
  final String? selectedLabel;
  final void Function(String id, String label, String sail) onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fleet = ref.watch(activeBoatsProvider).value ?? const <Boat>[];
    return Builder(
      builder: (context) {
        final boats = <(String, String, String)>[];
        for (final b in fleet) {
          final name = b.boatName;
          final sail = b.sailNumber;
          final boatClass = b.boatClass;
          if (name.isNotEmpty || sail.isNotEmpty) {
            final label = [
              if (name.isNotEmpty) name,
              if (sail.isNotEmpty) '(Sail $sail)',
              if (boatClass.isNotEmpty) '— $boatClass',
            ].join(' ');
            boats.add((b.id, label, sail));
          }
        }

        if (boats.isEmpty) {
          return TextField(
            readOnly: true,
            decoration: InputDecoration(
              hintText: selectedLabel ?? 'No boats in fleet',
              prefixIcon: const Icon(Icons.sailing),
              border: const OutlineInputBorder(),
            ),
          );
        }

        return DropdownButtonFormField<String>(
          // ignore: deprecated_member_use
          // ignore: deprecated_member_use
          value: selectedId != null && boats.any((b) => b.$1 == selectedId)
              ? selectedId
              : null,
          isExpanded: true,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.sailing),
            border: OutlineInputBorder(),
            hintText: 'Select your boat',
          ),
          items: boats
              .map((b) => DropdownMenuItem(
                    value: b.$1,
                    child: Text(b.$2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13)),
                  ))
              .toList(),
          onChanged: (id) {
            if (id != null) {
              final match = boats.firstWhere((b) => b.$1 == id);
              onSelected(match.$1, match.$2, match.$3);
            }
          },
        );
      },
    );
  }
}
