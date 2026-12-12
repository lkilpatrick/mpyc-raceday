/// Pure Dart domain layer for RaceDay: plain models, repository and service
/// interfaces, and the race engine. No Flutter or backend imports; each
/// backend (Supabase today) implements these interfaces.
library;

export 'src/club/club.dart';
export 'src/club/club_repository.dart';
export 'src/comms/comms.dart';
export 'src/courses/course.dart';
export 'src/courses/course_repository.dart';
export 'src/events/race_event.dart';
export 'src/events/race_event_repository.dart';
export 'src/fleet/boat.dart';
export 'src/fleet/boat_repository.dart';
export 'src/members/member.dart';
export 'src/members/member_repository.dart';
export 'src/ops/checklists.dart';
export 'src/ops/incidents.dart';
export 'src/ops/maintenance.dart';
export 'src/ops/misc.dart';
export 'src/ops/weather.dart';
export 'src/race/finish_sheet.dart';
export 'src/race/scoring.dart';
export 'src/race/start_sequence.dart';
export 'src/raceday/race_day.dart';
export 'src/raceday/race_day_repositories.dart';
export 'src/services/auth_service.dart';
export 'src/services/file_storage.dart';
export 'src/services/functions_client.dart';
export 'src/tracking/tracking.dart';
