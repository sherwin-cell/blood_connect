// Security rules tests for Member IDs (BC-YYYY-000001).
//
// memberId, registrationYear, memberSequence and memberIdAssignedAt on
// users/{uid}, the yearly counters (member_id_counters/{year}) and the ID
// claims (member_ids/{memberId}) are written only by blood_connect_backend
// with the Admin SDK. No client, owner or PRC admin, may write them.
//
// Run against the Firestore emulator (requires Java 21):
//   firebase emulators:exec --only firestore "node tests/firestore/member-id-rules.test.cjs"

const fs = require("node:fs");
const path = require("node:path");
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require("@firebase/rules-unit-testing");
const {
  doc,
  setDoc,
  updateDoc,
  getDoc,
  deleteDoc,
  deleteField,
  serverTimestamp,
} = require("firebase/firestore");

const PROJECT_ID = "blood-connect-12ac2";
const RULES_PATH = path.join(__dirname, "..", "..", "firestore.rules");

async function main() {
  const testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: {
      host: "127.0.0.1",
      port: 8080,
      rules: fs.readFileSync(RULES_PATH, "utf8"),
    },
  });

  const userId = "member-user-001";
  const newId = "member-new-001";
  const adminId = "member-admin-001";

  let passed = 0;
  let failed = 0;

  async function test(name, operation, shouldSucceed) {
    try {
      if (shouldSucceed) {
        await assertSucceeds(operation());
      } else {
        await assertFails(operation());
      }
      console.log(`PASS: ${name}`);
      passed++;
    } catch (error) {
      console.error(`FAIL: ${name}`);
      console.error(error.message);
      failed++;
    }
  }

  async function seed() {
    await testEnv.clearFirestore();
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "users", adminId), { uid: adminId, role: "admin" });
      await setDoc(doc(db, "users", userId), {
        uid: userId,
        role: "user",
        fullName: "Juan Dela Cruz",
        phoneNumber: "09170000000",
        faceVerified: false,
        profileCompleted: true,
        memberId: "BC-2026-000001",
        registrationYear: 2026,
        memberSequence: 1,
        memberIdAssignedAt: new Date("2026-03-01T00:00:00Z"),
      });
      await setDoc(doc(db, "member_id_counters", "2026"), {
        year: 2026,
        lastSequence: 1,
      });
      await setDoc(doc(db, "member_ids", "BC-2026-000001"), {
        uid: userId,
        memberId: "BC-2026-000001",
      });
    });
  }

  const db = (uid) => testEnv.authenticatedContext(uid).firestore();
  const users = (uid, id) => doc(db(uid), "users", id);

  try {
    // ---------------------------------------------------------------
    // Registration (users/{uid} create)
    // ---------------------------------------------------------------
    await seed();
    await test(
      "New user can still create their profile stub (as createUserProfile does)",
      () =>
        setDoc(users(newId, newId), {
          uid: newId,
          email: "new@example.test",
          profileCompleted: false,
          faceVerified: false,
          createdAt: serverTimestamp(),
        }),
      true
    );

    for (const [field, value] of [
      ["memberId", "BC-2026-000099"],
      ["registrationYear", 2026],
      ["memberSequence", 99],
      ["memberIdAssignedAt", serverTimestamp()],
    ]) {
      await seed();
      await test(
        `New user cannot create their profile with ${field}`,
        () =>
          setDoc(users(newId, newId), {
            uid: newId,
            email: "new@example.test",
            profileCompleted: false,
            [field]: value,
          }),
        false
      );
    }

    // ---------------------------------------------------------------
    // Owner updates
    // ---------------------------------------------------------------
    await seed();
    await test(
      "Owner can still edit their profile (Member ID untouched)",
      () =>
        updateDoc(users(userId, userId), {
          fullName: "Juan Miguel Dela Cruz",
          updatedAt: serverTimestamp(),
        }),
      true
    );

    await seed();
    await test(
      "Owner cannot change their Member ID",
      () => updateDoc(users(userId, userId), { memberId: "BC-2026-000777" }),
      false
    );

    await seed();
    await test(
      "Owner cannot change their member sequence or year",
      () =>
        updateDoc(users(userId, userId), {
          memberSequence: 2,
          registrationYear: 2025,
        }),
      false
    );

    await seed();
    await test(
      "Owner cannot remove their Member ID",
      () => updateDoc(users(userId, userId), { memberId: deleteField() }),
      false
    );

    await seed();
    await test(
      "Owner cannot overwrite the whole profile without the Member ID",
      () =>
        setDoc(users(userId, userId), {
          uid: userId,
          role: "user",
          fullName: "Juan Dela Cruz",
          phoneNumber: "09170000000",
          faceVerified: false,
          profileCompleted: true,
        }),
      false
    );

    await seed();
    await test(
      "A user without a Member ID cannot give themselves one",
      async () => {
        await testEnv.withSecurityRulesDisabled((context) =>
          setDoc(doc(context.firestore(), "users", newId), {
            uid: newId,
            role: "user",
          })
        );
        return updateDoc(users(newId, newId), { memberId: "BC-2026-000002" });
      },
      false
    );

    // ---------------------------------------------------------------
    // PRC admins
    // ---------------------------------------------------------------
    await seed();
    await test(
      "PRC admin can read a user's Member ID",
      () => getDoc(users(adminId, userId)),
      true
    );

    await seed();
    await test(
      "PRC admin can still update other user fields",
      () =>
        updateDoc(users(adminId, userId), {
          fullName: "Updated by PRC",
          updatedAt: serverTimestamp(),
        }),
      true
    );

    await seed();
    await test(
      "PRC admin cannot edit a Member ID",
      () => updateDoc(users(adminId, userId), { memberId: "BC-2026-000005" }),
      false
    );

    await seed();
    await test(
      "PRC admin cannot remove a Member ID",
      () => updateDoc(users(adminId, userId), { memberSequence: deleteField() }),
      false
    );

    // ---------------------------------------------------------------
    // Counters and claims
    // ---------------------------------------------------------------
    await seed();
    await test(
      "User cannot read the yearly counter",
      () => getDoc(doc(db(userId), "member_id_counters", "2026")),
      false
    );

    await seed();
    await test(
      "User cannot change the yearly counter",
      () =>
        setDoc(doc(db(userId), "member_id_counters", "2026"), {
          year: 2026,
          lastSequence: 0,
        }),
      false
    );

    await seed();
    await test(
      "User cannot create next year's counter",
      () =>
        setDoc(doc(db(userId), "member_id_counters", "2027"), {
          year: 2027,
          lastSequence: 500,
        }),
      false
    );

    await seed();
    await test(
      "User cannot claim a Member ID",
      () =>
        setDoc(doc(db(newId), "member_ids", "BC-2026-000002"), { uid: newId }),
      false
    );

    await seed();
    await test(
      "PRC admin can read counters and claims",
      async () => {
        await getDoc(doc(db(adminId), "member_id_counters", "2026"));
        return getDoc(doc(db(adminId), "member_ids", "BC-2026-000001"));
      },
      true
    );

    await seed();
    await test(
      "PRC admin cannot reset a counter",
      () =>
        updateDoc(doc(db(adminId), "member_id_counters", "2026"), {
          lastSequence: 0,
        }),
      false
    );

    await seed();
    await test(
      "PRC admin cannot delete a claim (numbers are never reused)",
      () => deleteDoc(doc(db(adminId), "member_ids", "BC-2026-000001")),
      false
    );

    console.log("\n--- TEST SUMMARY ---");
    console.log(`Passed: ${passed}`);
    console.log(`Failed: ${failed}`);
    if (failed > 0) process.exitCode = 1;
  } finally {
    await testEnv.cleanup();
  }
}

main().catch((error) => {
  console.error("Test setup failed:", error);
  process.exitCode = 1;
});
