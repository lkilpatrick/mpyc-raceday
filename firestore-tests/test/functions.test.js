// Cloud Functions tests for the role sync. The handlers run in-process
// (via .run) against the Auth and Firestore emulators.
const {test, before} = require("node:test");
const assert = require("node:assert/strict");
const path = require("node:path");

process.env.GCLOUD_PROJECT = process.env.GCLOUD_PROJECT || "demo-mpyc-raceday";
const fns = require(path.join(__dirname, "..", "..", "functions", "src", "index.js"));
const admin = require(path.join(__dirname, "..", "..", "functions", "node_modules", "firebase-admin"));

let db;
before(() => {
  db = admin.firestore();
});

/** Build a callable request the way the Functions runtime would. */
async function callAs(fn, uid, data = {}) {
  const user = await admin.auth().getUser(uid);
  return fn.run({
    data,
    auth: {
      uid,
      token: {uid, email: user.email, email_verified: user.emailVerified, ...(user.customClaims || {})},
    },
    rawRequest: {},
  });
}

/** Run the onMemberWritten trigger for a before/after pair. */
async function runMemberTrigger(memberId, before, after) {
  const snap = (data) => ({exists: data != null, data: () => data});
  await fns.onMemberWritten.run({
    params: {memberId},
    data: {before: snap(before), after: snap(after)},
  });
}

test("seedTestAdmin is no longer exported", () => {
  assert.equal(fns.seedTestAdmin, undefined);
});

test("syncMyRoles rejects unauthenticated calls", async () => {
  await assert.rejects(fns.syncMyRoles.run({data: {}, rawRequest: {}}), /Authentication required/);
});

test("self-signup with a member's unverified email gets no roles", async () => {
  await db.doc("members/cs-victim").set({
    email: "victim@example.com", roles: ["web_admin"], isActive: true,
  });
  const mallory = await admin.auth().createUser({email: "victim@example.com", password: "password123"});
  const res = await callAs(fns.syncMyRoles, mallory.uid);
  assert.equal(res.memberId, null);
  assert.deepEqual(res.roles, []);
  assert.equal((await db.doc(`user_roles/${mallory.uid}`).get()).exists, false);
  assert.equal((await db.doc("members/cs-victim").get()).data().firebaseUid, undefined);
});

test("a verified email links the member and copies canonical roles", async () => {
  await db.doc("members/cs-frank").set({
    email: "frank@example.com", roles: ["skipper"], isActive: true,
  });
  const frank = await admin.auth().createUser({email: "frank@example.com", emailVerified: true});
  const res = await callAs(fns.syncMyRoles, frank.uid);
  assert.equal(res.memberId, "cs-frank");
  assert.deepEqual(res.roles, ["skipper"]);
  assert.equal((await db.doc("members/cs-frank").get()).data().firebaseUid, frank.uid);
});

test("a legacy self-written mirror doc claiming admin is ignored", async () => {
  const carol = await admin.auth().createUser({email: "carol@example.com"});
  await admin.auth().setCustomUserClaims(carol.uid, {memberId: "cs-carol"});
  await db.doc("members/cs-carol").set({
    email: "carol@example.com", roles: ["rc_chair"], firebaseUid: carol.uid, isActive: true,
  });
  await db.doc(`members/${carol.uid}`).set({roles: ["web_admin"], firebaseUid: carol.uid});

  const res = await callAs(fns.syncMyRoles, carol.uid);
  assert.equal(res.memberId, "cs-carol");
  assert.deepEqual(res.roles, ["rc_chair"]);
  assert.deepEqual((await db.doc(`user_roles/${carol.uid}`).get()).data().roles, ["rc_chair"]);
});

test("a user with only a self-written member doc gets no roles", async () => {
  const eve = await admin.auth().createUser({email: "eve@example.com", emailVerified: true});
  await db.doc(`members/${eve.uid}`).set({
    email: "eve@example.com", roles: ["web_admin"], firebaseUid: eve.uid,
  });
  const res = await callAs(fns.syncMyRoles, eve.uid);
  assert.equal(res.memberId, null);
  assert.equal((await db.doc(`user_roles/${eve.uid}`).get()).exists, false);
});

test("onMemberWritten keeps user_roles in step with admin edits", async () => {
  const dave = await admin.auth().createUser({email: "dave@example.com"});
  const base = {email: "dave@example.com", firebaseUid: dave.uid, isActive: true};
  await db.doc("members/cs-dave").set({...base, roles: ["crew", "skipper"]});
  await runMemberTrigger("cs-dave", {...base, roles: ["crew"]}, {...base, roles: ["crew", "skipper"]});
  assert.deepEqual((await db.doc(`user_roles/${dave.uid}`).get()).data().roles, ["crew", "skipper"]);

  await db.doc("members/cs-dave").update({isActive: false});
  await runMemberTrigger("cs-dave", {...base, roles: ["crew", "skipper"]},
    {...base, roles: ["crew", "skipper"], isActive: false});
  assert.deepEqual((await db.doc(`user_roles/${dave.uid}`).get()).data().roles, []);

  await db.doc("members/cs-dave").delete();
  await runMemberTrigger("cs-dave", {...base, roles: ["crew"]}, null);
  assert.equal((await db.doc(`user_roles/${dave.uid}`).get()).exists, false);
});

test("migrateUserRoles requires web_admin and removes duplicate mirror docs", async () => {
  const boss = await admin.auth().createUser({email: "boss@example.com"});
  await db.doc("members/cs-boss").set({
    email: "boss@example.com", roles: ["web_admin"], firebaseUid: boss.uid, isActive: true,
  });
  await db.doc(`members/${boss.uid}`).set({
    email: "boss@example.com", roles: ["web_admin"], firebaseUid: boss.uid,
  });
  const erin = await admin.auth().createUser({email: "erin@example.com"});
  await db.doc("members/cs-erin").set({
    email: "erin@example.com", roles: ["crew"], firebaseUid: erin.uid, isActive: true,
  });
  await callAs(fns.syncMyRoles, erin.uid);
  await assert.rejects(callAs(fns.migrateUserRoles, erin.uid), /web_admin role required/);

  await callAs(fns.syncMyRoles, boss.uid);
  const dry = await callAs(fns.migrateUserRoles, boss.uid, {dryRun: true});
  assert.ok(dry.mirrorDocsDeleted >= 1);
  assert.equal((await db.doc(`members/${boss.uid}`).get()).exists, true);

  const res = await callAs(fns.migrateUserRoles, boss.uid);
  assert.ok(res.mirrorDocsDeleted >= 1);
  assert.equal((await db.doc(`members/${boss.uid}`).get()).exists, false);
  assert.equal((await db.doc("members/cs-boss").get()).exists, true);
});

test("sendNotification is limited to web_admin / rc_chair", async () => {
  const gus = await admin.auth().createUser({email: "gus@example.com"});
  await db.doc("members/cs-gus").set({
    email: "gus@example.com", roles: ["crew"], firebaseUid: gus.uid, isActive: true,
  });
  await callAs(fns.syncMyRoles, gus.uid);
  await assert.rejects(
    callAs(fns.sendNotification, gus.uid, {to: "+15555550100", message: "hi", channel: "sms"}),
    /role required/);
});

test("createMemberPortalSession only opens the caller's own portal", async () => {
  const hal = await admin.auth().createUser({email: "hal@example.com"});
  await db.doc("members/cs-hal").set({
    email: "hal@example.com", memberNumber: "1001", roles: ["crew"], firebaseUid: hal.uid, isActive: true,
  });
  await callAs(fns.syncMyRoles, hal.uid);
  await assert.rejects(
    callAs(fns.createMemberPortalSession, hal.uid, {membershipNumber: "2002"}),
    /only open your own member portal/);
  // Own number passes the check (then fails later on the missing Clubspot key).
  await assert.rejects(
    callAs(fns.createMemberPortalSession, hal.uid, {membershipNumber: "1001"}),
    (err) => !/only open your own/.test(err.message));
});
