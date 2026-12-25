# Race Day feature verification

## Rehearse a close finish and loss of signal · December 24, 2026

From the repository root, run these 35 checks with Flutter 3.38.5. They use
fictional boats, an in-memory store and fake repositories. No sign-in, GPS
permission or database seed is needed.

```sh
flutter pub get
flutter test --no-pub test/widget/rc_finish_flow_test.dart test/unit/timing/offline_finishes_test.dart test/unit/skipper/offline_tracks_test.dart test/widget/track_upload_status_test.dart
```

| Sample race | Expected result |
|---|---|
| Tap **FINISH** twice, 450 ms apart. Assign 101 and then 202. | The two times stay 450 ms apart. Sail 101 places first and 202 second. Undo during the countdown keeps Scoring open. |
| Check in sails 100 through 135 on a 360 × 560 screen. | Scroll to 135 and select it. The finish links to check-in `entry-135`. |
| Start Review with 101 scored. Record 202 while the DNF confirmation is open. | Confirmation stops, both finishes survive and the next review offers **FINALIZE** without a DNF. |
| Refuse the save for 101, reopen Review and retry. | Finalization stays blocked until the refusal is resolved. Retry keeps the original timestamp and ID. |
| Refuse GPS uploads for skippers 101 and 909 sharing a phone. | Each skipper sees only their own track on Skipper Home. A retry sends only the outstanding data. |

### Field check still needed

Use a disposable test race with two RC phones and a skipper. Start online
and check in 101 and 202. On the first RC phone, score 101, disconnect
and assign a finish to 202. Keep the skipper offline during **Upload Track**.
On the second RC phone, open the DNF confirmation and leave it open.
Reconnect the first phone and wait for 202 to sync before confirming on the
second. Verify that Review stops for the changed scores. Then reconnect
the skipper and check that the track appears once with its final position.
Record the device models and app versions with any discrepancies.

## Feature inventory · December 13, 2026

Coverage follows the [Features page](../site/src/pages/features.html) in order. The 11 Coming soon entries include repeated roadmap items and are excluded. Each row describes the scope actually checked.

- **Browser** means the listed step worked in Chrome. A dialog check does not establish save or deletion behavior.
- **Automated** means the stated component or database check passed. Physical delivery and cross-device behavior require separate tests.
- **Field** means this behavior was not verified end to end and needs a phone or live environment.

The browser pass used fictional December data and local Supabase. The public documentation was also read on the deployed site. The local release check did not change production.

| # | Feature | Evidence | Check or remaining task |
|---:|---|---|---|
| 1 | Duty-aware access | Automated | Duty today, declined duty and role gates in mode_access. |
| 2 | Confirm or decline duty | Automated | Assignment and confirmation by roster slot in domain_crew_assignment_repository. Decline UI needs a handset. |
| 3 | RC Home | Automated | rc_session exercised live session updates and demo access on RC Home. |
| 4 | Guided six-step race flow | Automated | rc_race_flow checked step order and terminal states. A complete field run remains open. |
| 5 | Courses that suit the wind | Automated | course_recommendation and course_selection covered wind filtering and badges. |
| 6 | A course per fleet | Automated | Course selection and course ID mapping tested. Fleet reordering needs a phone check. |
| 7 | Save & Broadcast Courses | Automated | Push audience and course persistence covered separately. Phone delivery remains open. |
| 8 | Live check-in list | Automated | Boat repository and race_status_refresh tested. Four check-ins visible in the browser. |
| 9 | Live Race Map | Field | Check simultaneous handset movement, stale markers and reconnection on a chart. |
| 10 | Fleet Broadcast | Automated | Broadcast serialization, demo isolation and push audience tested. |
| 11 | Incidents on the water | Field | File a report from a handset with GPS and inspect it on a second device. |
| 12 | Pre-race checklists | Automated | Checklist item and completion logic tested. Actual signature collection remains open. |
| 13 | Race History | Automated | RcRaceHistoryScreen verified on iOS Simulator, Android Emulator and widget tests: shows finalized (CLUBSPOT READY) and abandoned entries and opens `/rc-race/:id`. |
| 14 | Practice Demo Race | Automated | Demo GPS waypoints and demo fleet lifecycle tested. No live race was started. |
| 15 | Works with patchy signal | Field | Retry tests passed. Verify banner and recovery through a real signal interruption. |
| 16 | RRS 26 countdown | Automated | start_sequence_controller covered 5-4-1-0 and missed ticks. |
| 17 | Listen for the horn | Automated | horn_detector tested threshold and duration. No microphone test in this pass. |
| 18 | Manual start | Automated | start_sequence_timer exercised manual start on a simulated clock. |
| 19 | Advance to the next signal | Automated | Controller and timer tests checked advancement without duplicate signals. |
| 20 | Individual recall | Automated | Individual recall kept the countdown running. |
| 21 | General recall | Automated | General recall cleared the start after the gun. Repeated recall tested. |
| 22 | Postpone | Automated | Postpone before and after the start, resume and abandon tested. |
| 23 | Shorten course | Field | Check the shortened-course message and S flag on separate devices. |
| 24 | Abandon race | Automated | Race cancellation tests and 17 database assertions covered abandon and reset. |
| 25 | One official clock | Automated | Official start persisted. Cross-device clock accuracy still needs a field run. |
| 26 | Tap to finish | Automated | finish_recorder checked elapsed time, ordering and duplicate taps. |
| 27 | Undo | Automated | Undo renumbered later finishers in finish_recorder. |
| 28 | Letter scores | Automated | Letter scores round-tripped. A local withdrawal left zero finish rows. Guide now requires RC scoring. |
| 29 | Moves on by itself | Automated | RcScoringStep verified on iOS Simulator, Android Emulator and widget tests: auto-advances to Review once every checked-in boat has a finish record. |
| 30 | Race summary | Automated | RcReviewStep verified on iOS Simulator, Android Emulator and widget tests: displays event, course, check-in count, start method, finish table and race notes. |
| 31 | Finalize | Automated | Finalized race guards and DNF & FINALIZE dialog verified on iOS Simulator, Android Emulator and widget tests. |
| 32 | Ready for Clubspot export | Automated | RcReviewStep displays Ready for Clubspot Export after finalize on iOS Simulator, Android Emulator and widget tests. External score transfer is planned. |
| 33 | Undo an abandon | Automated | race_control covered undo before and after the gun. |
| 34 | Cancel & reset race | Automated | Cancellation, check-in retention and demo reseeding tested with fakes and SQL. |
| 35 | Skipper profile | Automated | SkipperProfileScreen verified on iOS Simulator, Android Emulator and widget tests (fixed async name prefill): saves boat selection and restores on reopen. |
| 36 | Race status at a glance | Field | Walk through every skipper status on a separate signed-in device. |
| 37 | The posted course | Field | Compare two fleet-specific course postings on skipper devices. |
| 38 | Weather bar | Field | Check freshness on each skipper screen with actual station data. |
| 39 | One-tap check-in | Automated | Skipper check-in and first position tested. Four local check-ins rendered. |
| 40 | Race timer | Field | Open a skipper session after the gun and compare its timer to the RC. |
| 41 | Live race stats | Field | Measure speed, distance and wake lock on a moving device. |
| 42 | GPS track recording | Automated | Track buffering, retry and iOS/Android background settings tested. No field track. |
| 43 | Finish zone | Field | Cross a finish zone and inspect the uploaded track after finishing. |
| 44 | Withdraw / DNF | Automated | Database status changed in a rolled-back transaction. Phone tracking stop needs a field test. |
| 45 | Protests without paper | Field | Check mobile protest submission, reference number and attachments. |
| 46 | Results | Automated | Race results tests covered corrected time and scores. Personal highlighting needs phone QA. |
| 47 | Rules quick reference | Automated | Fixed RRS 26 timing (5-4-1-0) and added Search Rulebook / Situation Advisor buttons; rule search, detail view and back navigation verified on iOS Simulator, Android Emulator and widget tests. |
| 48 | Situation Advisor | Automated | Web Crossing check plus full 4-step mobile decision tree (Crossing + Contact -> Rule 14 -> View full rule -> Back) verified on iOS Simulator, Android Emulator and widget tests. |
| 49 | Crew profile | Automated | CrewProfileScreen verified on iOS Simulator, Android Emulator and widget tests (fixed async name prefill): saves boat and position and restores both on reopen. |
| 50 | Big race timer | Automated | CrewHomeScreen verified across all five states (no active race, start pending, racing timer, abandoned, complete) in widget tests. Cross-device clock sync remains field. |
| 51 | Your boat and position | Automated | CrewHomeScreen badge verified against saved CrewProfileScreen boat and position on iOS Simulator, Android Emulator and widget tests. |
| 52 | Incident reports | Field | File an incident from Crew mode and verify attribution. |
| 53 | Rules reference | Automated | Shared RacingRulesReferenceScreen verified on iOS Simulator, Android Emulator and widget tests with direct access to searchable rulebook and Situation Advisor. |
| 54 | Water check-in and checkout | Automated | Water reminder timing tested. Confirm Check In and Check Out on the water roster with two users. |
| 55 | Deliberately simple | Automated | Mode tests restricted racing users from viewer routes. |
| 56 | Home | Field | Verify the onshore Watch Live banner during a transmitted race. |
| 57 | Live | Automated | Delayed feed tested in SQL and with a four-boat web viewer. Native chart remains open. |
| 58 | Results | Field | Check the native onshore results list against all three demo races. |
| 59 | Weather | Field | Verify fresh readings on an onshore phone. |
| 60 | For every member | Automated | mode_access checked Member-only access and duty exceptions. |
| 61 | Live public broadcast | Automated | Worker and public_race SQL checked delayed anonymous output and idle state. |
| 62 | RC-controlled | Automated | Isolated SQL started and stopped a broadcast and denied anonymous control. |
| 63 | Fleet tracker | Automated | Worker tests exercised lost trackers and standings. Browser demo showed ten boats. |
| 64 | Race replays | Browser | Played, paused, stepped and scrubbed three four-boat replays at 390 and 1440 px. |
| 65 | Publish a replay | Automated | Local SQL tested publish, guest lookup, unpublish, role denial and withdrawal on reopen. |
| 66 | Course 29 demo | Browser | Restarted both embedded demos and the standalone simulation. |
| 67 | Sign-in page links | Browser | Docs opened at three widths. Public viewer and replay destinations checked independently. |
| 68 | Season Calendar | Browser | December grid, Add Event dialog and calendar CSV download verified. |
| 69 | Import the calendar | Browser | Import wizard opened. CSV and repository tests passed. Full XLSX import remains open. |
| 70 | Race Events | Browser | Show past events exposed the completed races. |
| 71 | Crew Management | Browser | Downloaded RaceDay_Rotation.csv with four rows of seven assignments each. |
| 72 | Smart replacements | Automated | Repository tests checked fair suggestions. Decline-to-reassignment remains open. |
| 73 | Event Check-Ins | Browser | Four boats, skipper links and Late Check-In dialog verified. |
| 74 | Fleet Broadcasts history | Browser | Demo broadcasts and history rendered. No external broadcast sent. |
| 75 | Dashboard | Browser | Demo weather, upcoming races, crew counts and course card rendered. |
| 76 | Reports | Browser | Opened all seven tabs and downloaded the season CSV. |
| 77 | The club course sheet | Browser | Checked rendered course list and diagrams. No navigation use tested. |
| 78 | Course editor | Browser | Opened Add Course. No changes saved. |
| 79 | Fleet & Boats | Browser | Checked boat owners, last race and counts. Opened Add Boat. |
| 80 | Checklist builder | Browser | Added a draft checklist item in the editor without saving changes. |
| 81 | Completion History and Compliance | Browser | Verified six signed-off records and one in progress in local data. |
| 82 | Incidents & Protests | Browser | Opened Report Incident and inspected a two-boat report with a cited rule. |
| 83 | Hearing request form | Browser | Generated a hearing request from the December 5 example. No physical print. |
| 84 | Maintenance | Browser | Opened New Request and Add Scheduled Item. Downloaded the maintenance report. |
| 85 | Live conditions | Browser | Three explicitly simulated stations rendered. Live station availability not established. |
| 86 | Club station first | Automated | Worker tested club, airport and Weather Underground priority. Corrected the guides. |
| 87 | Weather Analytics | Browser | Weather analytics displayed twelve readings over three race days. |
| 88 | Weather alerts | Automated | SQL tested push audience for an inserted alert. No real alert issued. |
| 89 | Create an account on the web | Automated | Signup validation, approval gate and isolated signup SQL tested. Inbox delivery remains open. |
| 90 | Admin approval | Automated | Role and membership SQL plus member_approval tests passed. |
| 91 | Six roles | Automated | Route access, mode access and 31 RLS assertions passed. |
| 92 | Sign in | Browser | Local admin signed in with email and password. Shared login gate requires email. |
| 93 | Password reset | Automated | Verified recovery and invalid callback handling in club_access tests. No live email sent. |
| 94 | Profile | Browser | Web profile loaded. Native emergency contacts and preferences still require device verification. |
| 95 | Clubspot roster preview | Browser | Five-person sample preview showed two new and three held. No real roster changes. |
| 96 | Course posted or changed | Automated | SQL verified course notification audience. Delivery not tested. |
| 97 | Fleet broadcasts | Automated | SQL tested broadcast audience and demo suppression. |
| 98 | Duty and crew | Automated | Assignment recipient tests passed in push SQL. |
| 99 | Incidents | Automated | Incident recipient tests passed in push SQL. |
| 100 | Maintenance | Automated | Maintenance assignment tests passed in push SQL. |
| 101 | Weather alerts | Automated | Weather alert recipient tests passed in push SQL. |
| 102 | One switch | Automated | Push opt-out tested in SQL. Profile switch needs end-to-end confirmation. |
| 103 | Rule 41 lockout | Automated | Viewer and mode tests covered restrictions during racing and restoration. |
| 104 | Delayed positions | Automated | Delayed positions verified in Worker tests and local SQL. |
| 105 | Anonymous public boats | Automated | Guest feed and replay payloads checked for identity leakage. |
| 106 | GPS during race activity | Automated | First position and background configuration tested. Verify tracking stops on physical phones. |
| 107 | Permissions with a reason | Field | Test permission denial and recovery with microphone, GPS and push on both platforms. |
| 108 | One app everywhere | Automated | Web release build, Android debug APK, Android API 36 Emulator (15/15 integration tests) and iOS 27.2 Simulator (15/15 integration tests) passed. |
| 109 | Supabase backend | Automated | All nine database suites ran against the disposable local project. |
| 110 | Cloudflare | Automated | Worker tests (27/27), GitHub Actions auto-deploy to `mpyc-raceday-trial`, `/api/health`, `/api/weather` and live `/docs/` verified. |
| 111 | Push | Automated | Outbox, audiences and Worker tests passed. No new device push was sent. |
