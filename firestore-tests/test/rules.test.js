// Firestore security rules tests. Run with `npm test` in this folder
// (starts the Auth, Firestore and Functions emulators).
const {test, before, after, beforeEach} = require("node:test");
const fs = require("node:fs");
const path = require("node:path");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("@firebase/rules-unit-testing");
const {doc, getDoc, setDoc, updateDoc, deleteDoc} = require("firebase/firestore");

let env;

before(async () => {
  const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8080").split(":");
  env = await initializeTestEnvironment({
    projectId: "demo-mpyc-raceday",
    firestore: {
      host,
      port: Number(port),
      rules: fs.readFileSync(path.join(__dirname, "..", "..", "firestore.rules"), "utf8"),
    },
  });
});

after(async () => {
  await env.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    // Canonical member records (keyed by Clubspot ID), linked to auth uids.
    await setDoc(doc(db, "members/cs-alice"), {
      firstName: "Alice", email: "alice@example.com",
      roles: ["crew"], firebaseUid: "alice", isActive: true,
    });
    await setDoc(doc(db, "members/cs-admin"), {
      firstName: "Ada", email: "ada@example.com",
      roles: ["web_admin"], firebaseUid: "ada", isActive: true,
    });
    // Server-written role records.
    await setDoc(doc(db, "user_roles/alice"), {roles: ["crew"], memberId: "cs-alice"});
    await setDoc(doc(db, "user_roles/ada"), {roles: ["web_admin"], memberId: "cs-admin"});
  });
});

const as = (uid) => env.authenticatedContext(uid).firestore();

test("a new self-registered user cannot create a member doc with admin roles", async () => {
  await assertFails(setDoc(doc(as("mallory"), "members/mallory"), {
    firstName: "Mallory", roles: ["web_admin"], firebaseUid: "mallory",
  }));
});

test("a new self-registered user cannot create a member doc at all", async () => {
  await assertFails(setDoc(doc(as("mallory"), "members/mallory"), {
    firstName: "Mallory", firebaseUid: "mallory",
  }));
});

test("a user cannot write their own user_roles doc", async () => {
  await assertFails(setDoc(doc(as("mallory"), "user_roles/mallory"), {roles: ["web_admin"]}));
  await assertFails(updateDoc(doc(as("alice"), "user_roles/alice"), {roles: ["web_admin"]}));
});

test("a member cannot change roles, role or firebaseUid on their own member doc", async () => {
  const db = as("alice");
  await assertFails(updateDoc(doc(db, "members/cs-alice"), {roles: ["web_admin"]}));
  await assertFails(updateDoc(doc(db, "members/cs-alice"), {role: "admin"}));
  await assertFails(updateDoc(doc(db, "members/cs-alice"), {firebaseUid: "someone-else"}));
  await assertFails(updateDoc(doc(db, "members/cs-alice"), {isActive: false}));
});

test("a member can update their own profile fields", async () => {
  const db = as("alice");
  await assertSucceeds(updateDoc(doc(db, "members/cs-alice"), {
    emergencyContact: {name: "Bob", phone: "555"},
  }));
  await assertSucceeds(updateDoc(doc(db, "members/cs-alice"), {appMode: "crew"}));
  await assertSucceeds(updateDoc(doc(db, "members/cs-alice"), {notificationsEnabled: false}));
});

test("a member cannot edit someone else's member doc", async () => {
  await assertFails(updateDoc(doc(as("alice"), "members/cs-admin"), {appMode: "rc"}));
});

test("a role written onto a member doc does not grant access", async () => {
  // Simulates a legacy UID-keyed doc a client wrote before this fix.
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "members/mallory"), {
      roles: ["web_admin"], firebaseUid: "mallory",
    });
  });
  const db = as("mallory");
  await assertFails(setDoc(doc(db, "settings/app"), {hacked: true}));
  await assertFails(getDoc(doc(db, "memberSyncLogs/x")));
});

test("roles from user_roles are honoured", async () => {
  await assertSucceeds(setDoc(doc(as("ada"), "settings/app"), {ok: true}));
  await assertFails(setDoc(doc(as("alice"), "settings/app"), {ok: true}));
});

test("admins keep full control of member docs", async () => {
  const db = as("ada");
  await assertSucceeds(updateDoc(doc(db, "members/cs-alice"), {roles: ["crew", "skipper"]}));
  await assertSucceeds(setDoc(doc(db, "members/new-member"), {firstName: "New"}));
  await assertSucceeds(deleteDoc(doc(db, "members/new-member")));
});

test("users can read only their own user_roles doc unless admin", async () => {
  await assertSucceeds(getDoc(doc(as("alice"), "user_roles/alice")));
  await assertFails(getDoc(doc(as("alice"), "user_roles/ada")));
  await assertSucceeds(getDoc(doc(as("ada"), "user_roles/alice")));
});
