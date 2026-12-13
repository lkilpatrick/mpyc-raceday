# Clubspot roster

## Before receiving credentials

Sign in with Supabase email as a web admin. Open Administration → Sync Dashboard
and select **Try sample preview**. Two fictional people qualify and three are
held (two share an email and one is inactive). This goes through the deployed
Edge Function and the database preview. It cannot write a roster, create
accounts or contact Clubspot. Close the preview to return to the dashboard.

## First real import

1. Request a read key scoped to the club and its Clubspot club ID. Enter them
   under System Settings → Clubspot and save. The key goes to Supabase Vault.
   Saving settings does not start an import.
2. Choose **Preview Clubspot import** in Sync Dashboard. Check counts and
   review held IDs in Clubspot. Only confirm after verifying the intended club.
   The first confirmed import binds that deployment to the Clubspot source ID.
3. **Confirm import** fetches the complete list again. If the preview no longer
   matches, preview again. Check the history row for the committed counts.
   If the connection drops, refresh history before retrying.
4. Verify the roster under Members. Each user signs up separately via Supabase,
   verifies their email, and waits for approval in Club access. Approving a
   unique, eligible match links the roster entry. Member is preselected.
   Clubspot tags never grant privileges. Regular signups still work independently.

## Boundaries

- Read only [Clubspot members](https://api.theclubspot.com/#members), including
  household members. No boats, scores, registrations, SSO or outbound writes.
- Roster identity uses club and Clubspot person ID. Public schema member rows
  remain subject to existing RLS. Sync updates names, phone, number, status,
  category and tags for eligible rows. Keep local roles, linked account ID,
  boat data, emergency contacts and profile preferences intact.
- The latest confirmed private snapshot includes matching data, household
  relationship, plan and dates. Exclude notes, birth dates and postal addresses.
  Inactive, disabled, incomplete, ambiguous and conflicting people are held.
  Resolve issues against the source or existing roster before retrying. No
  automatic deletion, deactivation or revocation for missing or inactive people.
  Existing local email conflicts need manual reconciliation.
- No scheduler. Refuse duplicate IDs, missing or empty pages, more than 20,000
  people, more than 500 pages or a fetch over 60 seconds. Check source access
  before using the real importer. Scope each club to its own project and key.

## Maintenance

Deploy migrations before the clubspot-roster Edge Function. Use the CLI
with --no-verify-jwt for this function only. The handler validates the supplied
bearer with Supabase Auth and checks administrator rights in the bound club
before reading Vault. Neither service credentials nor roster data come from
the browser. Keep both service RPCs inaccessible to anon and authenticated.

Run node --test supabase/functions/tests/roster.test.mjs and flutter test
test/widget/roster_preview_test.dart. Run supabase/tests/clubspot_roster_test.sql
only in an isolated migrated fixture database, never on the club project.
