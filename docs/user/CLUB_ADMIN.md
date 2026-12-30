# Club administration guide

The web dashboard at [mpyc-raceday.app](https://mpyc-raceday.app) is where
the season is planned and the club's data is kept. Sign in on a computer.
This guide walks a new club from an empty dashboard to its first race day,
in the order the setup depends on: club settings, fleets, boats, members,
courses, the season calendar, RC crews and checklists.

![The dashboard after sign-in](../../site/src/img/dashboard/dashboard.jpg)

## Who sees what

| Role | Dashboard pages |
| --- | --- |
| **Web Admin** | Everything, including Members, Sync Dashboard, System Settings and the **Club access** icon in the header |
| **RC Chair** | Dashboard, Season Calendar, Race Events, Event Check-Ins, Crew Management, Courses, Fleet & Boats, Fleet Broadcasts, Checklists, Incidents & Protests, Racing Rules, Situation Advisor, Weather, Maintenance |
| **Club Board** | Dashboard, Season Calendar, Reports |

Skippers, crew and members use the phone app only.

## Setup at a glance

| Step | Page | Who |
| --- | --- | --- |
| 1. Club name, map and race rules | System Settings | Web Admin |
| 2. Fleets | Fleet & Boats > Fleet Definitions | RC Chair |
| 3. Boats | Fleet & Boats > Boats | RC Chair |
| 4. Members and their access | Members, and the Club access icon | Web Admin |
| 5. Courses and marks | Courses | RC Chair |
| 6. The season's events | Season Calendar | RC Chair |
| 7. RC crew for each event | Race Events | RC Chair |
| 8. Checklists | Checklists | RC Chair |

You can do these in a different order, but skippers can only check in with a
boat that is in the fleet list, and only approved members see anything.

## Step 1: System Settings (Web Admin)

Open **System Settings** from the bottom of the menu. It has seven tabs.

### Race

![System Settings, Race tab](../../site/src/img/admin/settings-race.jpg)

- **Race Configuration:** pick the **Handicap System** (PHRF, IRC, ORC or One
  Design), the **Timing Precision** and the **Start Sequence** (3, 5 or
  10-minute).
- **Club Identity:** the **Club Full Name** and **Club Short Name** shown
  across the web and phone apps.
- **Race Area Map Defaults:** the **Center Latitude**, **Center Longitude** and
  **Default Zoom** the maps use before any marks are placed.

Choose **Save** at the bottom of the tab.

### Weather

Enter the stations the app reads: the **Ambient Weather Dashboard ID** for the
club's own station and its **Primary Station Display Name**, the **NWS /
Airport Station IDs**, the **NOAA CO-OPS Tide Station ID** and any **Weather
Underground Station IDs**. Set the units, the wind alert thresholds and the
polling interval. When the club station is unavailable the app falls back to
the airport stations and then Weather Underground.

### Clubspot

![System Settings, Clubspot tab](../../site/src/img/admin/settings-clubspot.jpg)

Email sign-in works without Clubspot. When the club is ready, ask Clubspot
support for an API key and club ID, enter them and choose **Save**. The key is
stored in a secure vault and the app cannot show it again. **Preview roster**
then lists the Clubspot roster on the **Sync Dashboard**. Imports are manual:
review each preview before saving any roster changes.

### The other tabs

- **Notifications:** Twilio fields for text messages and the notification
  triggers. Text message (SMS) alerts are **Coming soon**, so filling these in
  does not send texts yet.
- **Users:** points you to the Members page, where people are managed.
- **Data:** Export All Data, Import Historical Data and Purge Old Data are
  **Coming soon**.
- **Audit Log:** a record of administrative changes.

## Step 2: Fleets (RC Chair)

![Fleet Definitions](../../site/src/img/admin/fleet-definitions.jpg)

A fleet is a group of boats that race together and get their own course, such
as PHRF A or the Shields.

1. Open **Fleet & Boats** and choose the **Fleet Definitions** tab.
2. On an empty list, **Seed Default Fleets** adds PHRF A, PHRF B, Shields,
   Santana 22, Cruiser and RC Fleet in one go.
3. To add your own, choose **Add Fleet**, give it a **Fleet Name**, pick a
   **Fleet Type** (One Design or Handicap (PHRF)) and add a description.
4. Use the pencil to edit a fleet and the bin to delete one. Boats in a
   deleted fleet keep their assignment, but the fleet no longer appears in
   the pickers.

## Step 3: Boats (RC Chair)

![The boats list](../../site/src/img/dashboard/fleet.jpg)

The **Boats** tab is the master list skippers pick from when they check in.

- **Add Boat:** enter the **Sail Number**, **Boat Name**, **Owner/Skipper**,
  **Boat Class** and **PHRF Rating**, and assign the boat to a fleet.
- **Import CSV:** load many boats at once from a .csv file whose first row has
  the headings `Sail`, `Boat Name`, `Owner`, `Class` and `PHRF`. A row whose
  sail number already exists updates that boat instead of adding a second one.
  Rows with no sail number are skipped.
- The chips above the list filter by fleet or class, and **Search fleet...**
  finds a boat by sail number, name, owner or class.
- For club-owned committee boats, turn on **Race Committee Fleet** in the boat's
  details. The **RC Fleet** chip lists them.

## Step 4: Members and access (Web Admin)

There are two separate things here, and it helps to keep them apart:

- A **member record** on the **Members** page holds the person's details for
  the club: name, email, signal number, phone, emergency contact and boat.
- An **app account** is what someone creates when they sign up at
  mpyc-raceday.app. It has no club access until an administrator gives it
  roles in **Club access**.

### Member records

![The Members page, with emails and phone numbers hidden](../../site/src/img/admin/members.jpg)

1. Open **Members**. **Search members** finds people by name, signal number,
   email or boat, and **Active Only** hides inactive records.
2. **Add Member** opens **Edit Member**: First Name, Last Name and Email are
   required; Member #, Signal #, Phone, Emergency Contact Name, Emergency
   Phone, Boat Name, Sail #, Boat Class and PHRF Rating are optional.
3. Tick several people to use **Bulk actions**: add or remove a role, or
   deactivate or delete the selected records.
4. **Export CSV** downloads the current list.

Roles shown on the Members page come from the person's app account. You set
them in Club access, below.

### Approve new accounts

1. Choose the **Club access** icon (a person with a gear) at the top right of
   the dashboard. It lists every account that has verified its email.
2. New accounts show **Awaiting approval**. Choose **Edit roles** on one.
3. Tick the roles: **Member** (the race viewer only, preselected), Crew,
   Skipper, RC Chair, Club Board or Web Admin. Approval also links the account
   to a matching active Clubspot roster record by verified email, if there is
   exactly one.
4. Choose **Save roles**. To take access away later, clear every role; the
   button changes to **Remove access**.

Your own account shows **You** and cannot be edited from here, so you can't
remove your own access by mistake. Never grant roles on the strength of an
email address alone. Check the person against the club roster first.

### Clubspot roster (Web Admin)

The **Sync Dashboard** previews the club roster from Clubspot and matches it
to verified accounts. An administrator reviews duplicates and inactive
records, then approves the matches. The import never creates logins, changes
roles or writes back to Clubspot. Signing in with a Clubspot account or a
club signal number is **Coming soon**.

## Step 5: Courses (RC Chair)

![The course sheet](../../site/src/img/dashboard/courses.jpg)

**Courses** holds the club's course sheet, grouped by wind direction, with a
diagram and length in nautical miles for each course. When live wind is
available the sheet marks courses as **Recommended** or **Possible**.

- Choose a course to see its **Mark Sequence**, **Course Diagram**, **Race
  Area Map** and notes, and whether it **Can multiply (x2)**.
- **New Course** builds a course mark by mark, with port or starboard rounding
  and the finish at the committee boat or a club mark. Distances are
  calculated as you edit.
- **Manage** opens Course Configuration, where you add courses, edit the
  club's **Race Marks** and filter the list by wind direction, inflatable
  marks or long courses.

The race committee picks from these courses on the water. A course that isn't
here can't be chosen on race day.

## Step 6: The season calendar (RC Chair)

![The season calendar](../../site/src/img/dashboard/season-calendar.jpg)

**Season Calendar** shows a month at a time with upcoming events beside
it. If the current month has no events, it opens on the next scheduled
month. **Today** jumps back to the current month.

### Add events one at a time

Choose **Add Event** and fill in **Event Name** and **Date** (required), then
**Start Time**, **Description / Fleet Class**, **Location**, **Contact**,
**Race Committee**, **RC Fleet**, **Extra Info** and **Notes**. Choose
**Create**. Each new event gets four RC duty slots: PRO, Signal Boat, Mark Boat
and Safety Boat. To change an event, click it on the calendar, edit it and
choose **Save**, or **Delete Event**.

### Import a whole season

![Import Calendar](../../site/src/img/admin/import-calendar.jpg)

1. Choose **Import**. Export just the race schedule tab as a CSV file.
   Keep the file private if it contains contact details.
2. **Upload CSV:** choose **Choose .csv file**. The dialog shows how many rows
   it read.
3. **Column Mapping:** match your columns to Title, Start Date, Start Time,
   Description, Location, Contact, Race Committee, RC Fleet and Extra Info.
4. In **Validation Preview**, check the event count. A weekend listed as
   `July 17 & 18, 2027` creates an entry for each day. Fix invalid dates,
   times or duplicate title and date pairs in the file and upload it again.
5. **Confirm & Import** saves the events. Existing events with the same
   title and date keep their status, notes and crew assignments. Use
   `TBD` to withdraw a scheduled start time. Events marked `FYI only` in
   the title appear on the calendar without new RC duty slots.

**Export** downloads the calendar.

## Step 7: RC crews for each event (RC Chair)

![Race Events](../../site/src/img/dashboard/race-events.jpg)

**Race Events** lists every event with its date, series, status, PRO, crew
count and confirmations. Filter by series, status, date range or an assigned
crew member, and tick **Show past events** to see earlier ones. Tick several
events to **Cancel Selected** or **Reassign Crew**.

Click an event to open its details.

![An event's Crew & Notes tab](../../site/src/img/admin/event-crew.jpg)

- **Crew & Notes:** each duty slot has an **Assign member** picker that lists
  your active members, RC-qualified people first, with how many duties each
  already has. Drag one slot onto another to swap the people. **Auto-assign**
  fills the slots from the same list, giving each duty to the member with the
  fewest duties so far and never putting one person in two slots. Check the
  names before you send anything.
  **Notify All** sends every assigned person a notification; **Notify
  Unconfirmed** only reminds those who haven't confirmed. Write **PRO
  instructions / notes** and choose **Save Notes**.
- Assigned members confirm or decline from their phones. A decline suggests
  RC-qualified replacements.
- **Crew Management** shows everyone's RC duties across upcoming events.
  Choose **Export rotation report** and then **Download CSV** for a spreadsheet.
  Totals include past assignments even when their columns are hidden.

![An event's Race Data tab](../../site/src/img/admin/event-race-data.jpg)

- **Race Data:** the race session status, each fleet's course, the boats
  checked in and the finish results with elapsed and corrected times.
  **Reset Race to Setup** sends a race back to the start of the RC flow.

## Step 8: Checklists (RC Chair)

1. Open **Checklists** and choose **New Template**.
2. Give it a name, then **Add Category** for each section (for example Engine,
   Safety gear, Signals) and **Add Item** for each check.
3. On an item, **Toggle critical** makes it required before the checklist can
   be completed, **Toggle note required** asks for a note and **Toggle photo
   required** asks for a photo.
4. **Save Template**. **Duplicate** copies a template as a starting point.

The RC crew run these from their phones under **More > Checklists**.
**Completion History** and **Compliance** show who completed which checklist
and what is outstanding.

## On race day (RC Chair)

![Event Check-Ins](../../site/src/img/dashboard/check-ins.jpg)

- **Event Check-Ins** shows which boats have checked in for an event.
- **Fleet Broadcasts** keeps a history of every broadcast sent to the fleet.
- **Public broadcast:** open the event, choose **Public broadcast** and then
  **Start broadcast** to put the race on the public display at /watch/.
  Guests see the event name and course marks straight away, and anonymous boat
  positions delayed at least five minutes. Only one event can be on air at a
  time, and a broadcast ends after 12 hours. **Stop broadcast** ends it.
- **Public replay:** after results are finalized, open the event and choose
  **Public replay**, then **Publish replay** to add it to the replay archive.
  **Remove replay** takes it down. Reopening a race also removes its replay.

The [On the water](ON_THE_WATER.md) page has a printable race day checklist
for the committee boat.

## Safety and upkeep (RC Chair)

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

![Reports](../../site/src/img/dashboard/reports.jpg)

**Reports** summarizes the season: fleet size per event, active boats, RC
duties per volunteer, checklist compliance, incidents and conditions, with
CSV export.

## Troubleshooting

| Problem | What to do |
| --- | --- |
| A new member says they can't see anything | They need to verify their email, then appear in **Club access** as **Awaiting approval**. Give them roles there. Adding them on the Members page alone does not give access. |
| Someone isn't listed in Club access | They haven't verified their email yet. Ask them to open the newest confirmation email, or to sign up again if it expired. |
| A skipper can't find their boat at check-in | Add the boat on **Fleet & Boats**, or check its sail number matches what the skipper expects. |
| The calendar import rejects my file | The importer reads .csv only. Save the spreadsheet as CSV, keep one header row and check dates in the **Validation Preview**. |
| A boat import added nothing | The first row must be the headings, with one called `Sail`. Rows without a sail number are skipped. |
| An event has no duty slots | Events created with **Add Event** get PRO, Signal Boat, Mark Boat and Safety Boat. Imported events and older events may have none. |
| Nobody got the crew notification | Check each slot has a member, then use **Notify All**. Members need push notifications turned on in the phone app. |
| The race isn't on the public display | Check **Start broadcast** was chosen for that event. Only one event can be on air, and a broadcast ends after 12 hours. |
| A course is missing on the water | Add it under **Courses**. The RC can only pick courses on the course sheet. |
| Weather shows an old reading | Check the station IDs on the **Weather** settings tab. The app shows how old each reading is and falls back to other stations. |

## Coming soon

- iPhone and Android apps in the App Store and Google Play
- Text message (SMS) alerts
- Sending finalized results straight into Clubspot scoring
- Signing in with a Clubspot account
- Signing in with a club signal number
- Boat registration through the app
- Data export, historical import and purge in System Settings
- RaceDay for other yacht clubs, each with its own private setup
