import 'maintenance_repository.dart';

/// What kind of club asset a maintenance template applies to.
enum MaintenanceAssetKind { powerBoat, keelboat, raceEquipment }

/// A recurring maintenance task with sensible defaults for a sailing club's
/// race committee fleet and gear. Applying a template to an asset creates a
/// [ScheduledMaintenance] item (see [scheduleFromTemplate]).
class MaintenanceTemplate {
  const MaintenanceTemplate({
    required this.id,
    required this.title,
    required this.description,
    required this.intervalDays,
    required this.appliesTo,
  });

  final String id;
  final String title;
  final String description;
  final int intervalDays;
  final Set<MaintenanceAssetKind> appliesTo;
}

/// Club assets the schedule tracks by name, and what kind each one is.
/// The signal boat is a keelboat; mark and safety boats are RIBs/skiffs.
const clubMaintenanceAssets = <String, MaintenanceAssetKind>{
  "Duncan's Watch": MaintenanceAssetKind.keelboat,
  'Signal Boat': MaintenanceAssetKind.powerBoat,
  'Mark Boat': MaintenanceAssetKind.powerBoat,
  'Safety Boat': MaintenanceAssetKind.powerBoat,
  'Race Equipment': MaintenanceAssetKind.raceEquipment,
};

/// Every boat with an engine (all club boats, including the signal boat).
const _power = {MaintenanceAssetKind.powerBoat, MaintenanceAssetKind.keelboat};
const _boats = _power;

const maintenanceTemplates = <MaintenanceTemplate>[
  // ── Engines and fuel (every boat with a motor) ──
  MaintenanceTemplate(
    id: 'engine_pre_season',
    title: 'Engine pre-race check',
    description:
        'Oil level, coolant/telltale water flow, belts, kill cord, fuel '
        'level and vent. Start and run 5 minutes in neutral.',
    intervalDays: 14,
    appliesTo: _power,
  ),
  MaintenanceTemplate(
    id: 'engine_service',
    title: 'Engine service (oil, filters, impeller)',
    description:
        'Change engine/gear oil and fuel filter, replace raw-water impeller, '
        'check anodes and spark plugs. Log engine hours.',
    intervalDays: 180,
    appliesTo: _power,
  ),
  MaintenanceTemplate(
    id: 'fuel_system',
    title: 'Fuel system inspection',
    description:
        'Inspect fuel lines, primer bulb, tank straps and water separator; '
        'drain water from the separator.',
    intervalDays: 90,
    appliesTo: _power,
  ),
  MaintenanceTemplate(
    id: 'battery',
    title: 'Battery and charging check',
    description:
        'Terminals clean and tight, voltage at rest above 12.6 V, charger '
        'or shore power working, battery box secured.',
    intervalDays: 30,
    appliesTo: _power,
  ),
  // ── Safety ──
  MaintenanceTemplate(
    id: 'safety_gear',
    title: 'Safety gear inventory',
    description:
        'PFDs for full crew, throwable, flares in date, fire extinguisher '
        'charged, sound signal, first aid kit stocked, bailer/bilge pump.',
    intervalDays: 30,
    appliesTo: _boats,
  ),
  MaintenanceTemplate(
    id: 'vhf_radio',
    title: 'VHF radio check',
    description:
        'Radio check on the race channel, antenna and connector, handheld '
        'batteries charged, DSC/MMSI programmed.',
    intervalDays: 30,
    appliesTo: {
      MaintenanceAssetKind.powerBoat,
      MaintenanceAssetKind.keelboat,
      MaintenanceAssetKind.raceEquipment,
    },
  ),
  MaintenanceTemplate(
    id: 'nav_lights',
    title: 'Navigation lights and electrics',
    description: 'Running and anchor lights work; check fuses and wiring.',
    intervalDays: 90,
    appliesTo: _boats,
  ),
  // ── Hull and deck ──
  MaintenanceTemplate(
    id: 'hull_inspection',
    title: 'Hull and tubes inspection',
    description:
        'Hull damage, RIB tube pressure and seams, drain plugs, bilge dry, '
        'cleats and towing points secure.',
    intervalDays: 60,
    appliesTo: _boats,
  ),
  MaintenanceTemplate(
    id: 'bottom_clean',
    title: 'Bottom clean',
    description: 'Diver or haul-out clean; check prop, shaft and anodes.',
    intervalDays: 60,
    appliesTo: {MaintenanceAssetKind.keelboat},
  ),
  MaintenanceTemplate(
    id: 'haul_out',
    title: 'Annual haul-out and survey',
    description:
        'Bottom paint, through-hulls and seacocks, rudder bearings, '
        'insurance survey items.',
    intervalDays: 365,
    appliesTo: _boats,
  ),
  MaintenanceTemplate(
    id: 'trailer',
    title: 'Trailer check',
    description: 'Tires, wheel bearings, lights, winch strap and safety chains.',
    intervalDays: 180,
    appliesTo: {MaintenanceAssetKind.powerBoat},
  ),
  // ── Signal boat rig ──
  MaintenanceTemplate(
    id: 'rigging',
    title: 'Standing rigging and halyards',
    description:
        'Shrouds, stays, pins and cotter rings, flag halyards free running '
        'and not chafed.',
    intervalDays: 90,
    appliesTo: {MaintenanceAssetKind.keelboat},
  ),
  MaintenanceTemplate(
    id: 'ground_tackle',
    title: 'Anchor and ground tackle',
    description:
        'Anchor, chain, rode and shackles (moused); enough scope for the '
        'deepest start line.',
    intervalDays: 90,
    appliesTo: {MaintenanceAssetKind.keelboat, MaintenanceAssetKind.powerBoat},
  ),
  // ── Race equipment ──
  MaintenanceTemplate(
    id: 'flags',
    title: 'Signal flag inventory',
    description:
        'Class flags, P, I, Z, U, black, X, first substitute, AP, N, S, C, '
        'L and blue flag present and not torn.',
    intervalDays: 60,
    appliesTo: {MaintenanceAssetKind.raceEquipment, MaintenanceAssetKind.keelboat},
  ),
  MaintenanceTemplate(
    id: 'horn',
    title: 'Horns and sound signals',
    description:
        'Air horn canisters full with spares, electric horn tested, '
        'starting gun/cannon cartridges in stock.',
    intervalDays: 30,
    appliesTo: {MaintenanceAssetKind.raceEquipment},
  ),
  MaintenanceTemplate(
    id: 'marks',
    title: 'Inflatable marks and anchors',
    description:
        'Marks hold pressure, valves and repair kit, mark anchors, rode and '
        'retrieval lines untangled; pump in the mark boat.',
    intervalDays: 30,
    appliesTo: {MaintenanceAssetKind.raceEquipment},
  ),
  MaintenanceTemplate(
    id: 'rc_kit',
    title: 'RC kit bag',
    description:
        'Clocks/stopwatches, hailer batteries, binoculars, hand bearing '
        'compass, clipboards, pencils, finish sheets, tablet charged.',
    intervalDays: 30,
    appliesTo: {MaintenanceAssetKind.raceEquipment},
  ),
];

/// Templates suggested for an asset kind.
List<MaintenanceTemplate> templatesFor(MaintenanceAssetKind kind) =>
    maintenanceTemplates.where((t) => t.appliesTo.contains(kind)).toList();

/// The asset kind for a schedule boat name, defaulting to power boat.
MaintenanceAssetKind assetKindFor(String boatName) =>
    clubMaintenanceAssets[boatName] ?? MaintenanceAssetKind.powerBoat;

/// A new schedule item for [boatName] from [template], first due one
/// interval from [now]. [existing] items with the same boat and title are
/// skipped (returns null) so templates can be re-applied safely.
ScheduledMaintenance? scheduleFromTemplate(
  MaintenanceTemplate template,
  String boatName, {
  required DateTime now,
  Iterable<ScheduledMaintenance> existing = const [],
}) {
  final dup = existing.any(
    (s) =>
        s.boatName == boatName &&
        s.title.toLowerCase() == template.title.toLowerCase(),
  );
  if (dup) return null;
  return ScheduledMaintenance(
    id: '',
    boatName: boatName,
    title: template.title,
    description: template.description,
    intervalDays: template.intervalDays,
    nextDueAt: now.add(Duration(days: template.intervalDays)),
  );
}
