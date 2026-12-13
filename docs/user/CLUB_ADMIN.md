# Club administration guide

The web dashboard at [mpyc-raceday.app](https://mpyc-raceday.app) is where
the season is planned and the club's data is kept. Sign in on a computer.

## Who sees what

| Role | Dashboard pages |
| --- | --- |
| **Web Admin** | Everything, including Members, Sync Dashboard and System Settings |
| **RC Chair** | Dashboard, Season Calendar, Race Events, Event Check-Ins, Crew Management, Courses, Fleet & Boats, Fleet Broadcasts, Checklists, Incidents & Protests, Racing Rules, Situation Advisor, Weather, Maintenance |
| **Club Board** | Dashboard, Season Calendar, Reports |

Skippers, crew and members use the phone app only.

## Approve new members (Web Admin)

1. Open **Members**. New accounts that have verified their email show as
   **Awaiting approval**.
2. Choose **Edit roles** and pick the roles: Member, Crew, Skipper, RC Chair,
   Club Board or Web Admin. **Member** is preselected and gives the race
   viewer only.
3. **Save roles**. To take access away, clear every role or choose **Remove
   access**.

Never grant roles on the strength of an email address alone. Check the person
against the club roster first.

### Clubspot roster (Web Admin)

The **Sync Dashboard** previews the club roster from Clubspot and matches it
to verified accounts. An administrator reviews duplicates and inactive
records, then approves the matches. The import never creates logins, changes
roles or writes back to Clubspot. It needs the club's Clubspot API key and
club ID in **System Settings**. Signing in with a Clubspot account or a
club signal number is **Coming soon**.

## Plan the season (RC Chair)

- **Season Calendar** shows every race event by series. Use **Import
  Calendar** to load a schedule from a .xlsx or .csv file: map the columns
  (Date, Event Name, Series, Start Time, Signal Boat, Mark Boat, Safety,
  Notes), check the **Validation Preview** and choose **Run Import**. Duty
  names in the file are matched to members.
- **Race Events** holds each event's details: date, course, RC crew, check-in
  and results.
- **Crew Management** shows RC duties for upcoming events and exports a
  rotation report as CSV. Select **Export rotation report**, then **Download CSV**.
  Totals include past assignments even when their columns are hidden.
  Assigned members get a notification and can confirm
  or decline from their phone. A decline suggests RC-qualified replacements.

## Courses and fleet (RC Chair)

- **Courses** holds the club's course sheet, grouped by wind direction, with
  a diagram for each course and its length in nautical miles. The course
  editor builds a course mark by mark, with port or starboard rounding and the
  finish at the committee boat or a club mark. Distances are calculated as you
  edit.
- **Fleet & Boats** is the master list of boats: sail number, name, owner,
  class and PHRF rating. Skippers pick their boat from this list when they
  check in.

## On race day (RC Chair)

- **Event Check-Ins** shows which boats have checked in for an event.
- **Fleet Broadcasts** keeps a history of every broadcast sent to the fleet.
- **Public broadcast:** open the event and choose **Start broadcast** to put
  the race on the public display at /watch/. Guests see the event name and
  course marks straight away, and anonymous boat positions delayed at least
  five minutes. Only one event can be on air at a time, and a broadcast ends
  after 12 hours. **Stop broadcast** ends it.
- **Public replay:** after results are finalized, open the event and choose
  **Public replay** to add it to the replay archive. The same control removes
  it. Reopening a race also removes its replay.

## Safety and upkeep (RC Chair)

- **Checklists:** build checklist templates with sections and items, and mark
  items that must be done. **Completion History** and **Compliance** show who
  completed which checklist and what is outstanding.
- **Incidents & Protests:** every report from the water, with the boats
  involved, GPS position and weather at the time. Move each one through its
  status, up to hearing and resolution, and generate a hearing request form.
- **Maintenance:** requests with priority and photos, a schedule for
  recurring jobs, and reports. Critical items show on the dashboard.

## Weather

**Current Weather** shows the live readings and **Weather Analytics** shows
conditions across race days. The app uses the club's own station when it is
connected. If it is unavailable, the app tries Monterey Regional Airport,
Marina Municipal Airport and then nearby Weather Underground stations.

## Reports (Club Board and Web Admin)

**Reports** summarizes the season: fleet size per event, active boats, RC
duties per volunteer, checklist compliance, incidents and conditions, with
CSV export.

## Coming soon

- iPhone and Android apps in the App Store and Google Play
- Text message (SMS) alerts
- Sending finalized results straight into Clubspot scoring
- Signing in with a Clubspot account
- Signing in with a club signal number
- Boat registration through the app
- Race Day for other yacht clubs, each with its own private setup
