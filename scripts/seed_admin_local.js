// Seed a test admin into the LOCAL Firebase emulators.
//
// Usage:
//   export FIRESTORE_EMULATOR_HOST=127.0.0.1:8080
//   export FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099
//   export SEED_ADMIN_PASSWORD='<any password for local testing>'
//   NODE_PATH=functions/node_modules node scripts/seed_admin_local.js
//
// This script refuses to run against production. Production admins are
// created by giving an existing member the web_admin role in the Members
// page (or in Clubspot); never commit a real password to this repo.

const admin = require("firebase-admin");

if (!process.env.FIRESTORE_EMULATOR_HOST || !process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  console.error("Refusing to run: set FIRESTORE_EMULATOR_HOST and FIREBASE_AUTH_EMULATOR_HOST.");
  process.exit(1);
}
const testPassword = process.env.SEED_ADMIN_PASSWORD;
if (!testPassword || testPassword.length < 8) {
  console.error("Set SEED_ADMIN_PASSWORD (8+ characters) for the local admin account.");
  process.exit(1);
}
const testEmail = process.env.SEED_ADMIN_EMAIL || "admin@mpyc.org";

admin.initializeApp({ projectId: "mpyc-raceday" });
const db = admin.firestore();

async function seedAdmin() {
  let uid;
  try {
    const existing = await admin.auth().getUserByEmail(testEmail);
    uid = existing.uid;
    await admin.auth().updateUser(uid, { password: testPassword });
    console.log("Auth user already exists, password updated. UID:", uid);
  } catch (err) {
    if (err.code !== "auth/user-not-found") throw err;
    const newUser = await admin.auth().createUser({
      email: testEmail,
      password: testPassword,
      displayName: "MPYC Admin",
    });
    uid = newUser.uid;
    console.log("Auth user created. UID:", uid);
  }

  await admin.auth().setCustomUserClaims(uid, { roles: ["web_admin"], memberId: "test-admin" });

  await db.collection("members").doc("test-admin").set({
    firstName: "MPYC",
    lastName: "Admin",
    email: testEmail,
    mobileNumber: "",
    memberNumber: "ADMIN-001",
    signalNumber: "1627",
    membershipStatus: "active",
    membershipCategory: "Staff",
    memberTags: ["admin", "rc"],
    clubspotId: "",
    roles: ["web_admin"],
    firebaseUid: uid,
    lastSynced: admin.firestore.FieldValue.serverTimestamp(),
    lastLogin: admin.firestore.FieldValue.serverTimestamp(),
    emergencyContact: { name: "", phone: "" },
    isActive: true,
  }, { merge: true });

  // Firestore rules read roles from /user_roles/{uid}. In production the
  // syncMyRoles function writes this; the emulator may not run functions.
  await db.collection("user_roles").doc(uid).set({
    roles: ["web_admin"],
    memberId: "test-admin",
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  });

  console.log(`Local admin ready: ${testEmail} (password from SEED_ADMIN_PASSWORD)`);
  process.exit(0);
}

seedAdmin().catch((err) => {
  console.error("Failed:", err.message);
  process.exit(1);
});
