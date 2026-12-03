// Security rules tests for face verification data.
//
// users/{uid}.faceVerified and .faceVerification are written only by the
// backend (Admin SDK); PRC admins can read but not change them.
// face_verification_attempts and
// face_verification_quota are backend-only: admins read, nobody writes.
//
// Run against the Firestore emulator (requires Java 21):
//   firebase emulators:exec --only firestore "node tests/firestore/face-verification-rules.test.cjs"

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
  getDocs,
  deleteDoc,
  deleteField,
  addDoc,
  collection,
  query,
  where,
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

  const userId = "face-user-001";
  const newUserId = "face-new-user-001";
  const otherId = "face-other-001";
  const adminId = "face-admin-001";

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
        fullName: "Test User",
        faceVerified: false,
        faceVerification: { result: "failed", score: 0.12, passed: false },
      });
      await setDoc(doc(db, "users", otherId), { uid: otherId, role: "user" });
      await setDoc(doc(db, "face_verification_attempts", "attempt-1"), {
        userId,
        day: "2026-11-23",
        outcome: "not_matched",
        counted: true,
        score: 0.12,
      });
      await setDoc(doc(db, "face_verification_quota", `${userId}_2026-11-23`), {
        userId,
        day: "2026-11-23",
        count: 5,
      });
      // Backend-only (Admin SDK): no client rule exists for these two.
      await setDoc(doc(db, "face_verification_lockout", userId), {
        userId,
        failedAttempts: 3,
        lockedUntil: new Date("2026-11-30T00:00:00Z"),
      });
      // The ID lock, independent of the face lock above.
      await setDoc(doc(db, "id_check_lockout", userId), {
        userId,
        failedAttempts: 3,
        lockedUntil: new Date("2026-11-30T00:00:00Z"),
      });
      // Legacy (the replaced 5-per-day limit): still backend-only.
      await setDoc(doc(db, "id_check_quota", userId), {
        userId,
        checks: [new Date("2026-11-29T01:00:00Z"), new Date("2026-11-29T02:00:00Z")],
        freeReread: {
          idImageUrl: `secure://image/blood_connect_private/${userId}/id_front/a.jpg`,
          grantedAt: new Date("2026-11-29T02:00:00Z"),
        },
      });
    });
  }

  const db = (uid) => testEnv.authenticatedContext(uid).firestore();
  const guest = () => testEnv.unauthenticatedContext().firestore();

  try {
    // ------------------------------------------------------------------
    // users/{uid}: verification fields are not client-writable
    // ------------------------------------------------------------------

    await seed();
    await test(
      "Owner cannot set faceVerified: true",
      () => updateDoc(doc(db(userId), "users", userId), { faceVerified: true }),
      false
    );

    await seed();
    await test(
      "Owner cannot rewrite the faceVerification map",
      () => updateDoc(doc(db(userId), "users", userId), {
        faceVerification: { result: "verified", passed: true, score: 0.99 },
      }),
      false
    );

    await seed();
    await test(
      "Owner cannot change a nested faceVerification field",
      () => updateDoc(doc(db(userId), "users", userId), { "faceVerification.passed": true }),
      false
    );

    await seed();
    await test(
      "Owner cannot sneak faceVerified in with a profile edit",
      () => setDoc(doc(db(userId), "users", userId),
        { fullName: "New Name", faceVerified: true }, { merge: true }),
      false
    );

    await seed();
    await test(
      "Owner can still edit ordinary profile fields",
      () => updateDoc(doc(db(userId), "users", userId), { fullName: "New Name" }),
      true
    );

    await seed();
    await test(
      "New account cannot start verified",
      () => setDoc(doc(db(newUserId), "users", newUserId), {
        uid: newUserId, role: "user", faceVerified: true,
      }),
      false
    );

    await seed();
    await test(
      "New account cannot plant a faceVerification map",
      () => setDoc(doc(db(newUserId), "users", newUserId), {
        uid: newUserId, role: "user", faceVerified: false,
        faceVerification: { result: "verified", score: 0.99, provider: "opencv_sface" },
      }),
      false
    );

    await seed();
    await test(
      "New account without verification fields is allowed",
      () => setDoc(doc(db(newUserId), "users", newUserId), {
        uid: newUserId, role: "user", faceVerified: false,
      }),
      true
    );

    await seed();
    await test(
      "Another user cannot mark someone verified",
      () => updateDoc(doc(db(otherId), "users", userId), { faceVerified: true }),
      false
    );

    await seed();
    await test(
      "PRC admin cannot manually approve a user (verification is automatic)",
      () => updateDoc(doc(db(adminId), "users", userId), {
        faceVerified: true,
        faceVerification: { result: "approved_by_admin", reviewedBy: adminId },
      }),
      false
    );

    // ------------------------------------------------------------------
    // id_verifications: the ID-first flow must be able to check for an ID
    // ------------------------------------------------------------------

    await seed();
    await test(
      "Owner can check for their ID before submitting one (missing doc)",
      () => getDoc(doc(db(newUserId), "id_verifications", newUserId)),
      true
    );

    await seed();
    await test(
      "Another user still cannot probe someone else's ID record",
      () => getDoc(doc(db(otherId), "id_verifications", newUserId)),
      false
    );

    await seed();
    await test(
      "Guest cannot probe ID records",
      () => getDoc(doc(guest(), "id_verifications", newUserId)),
      false
    );

    // ------------------------------------------------------------------
    // face_verification_attempts: admin read, no client writes
    // ------------------------------------------------------------------

    await seed();
    await test(
      "Admin can read attempt history",
      () => getDocs(query(collection(db(adminId), "face_verification_attempts"),
        where("userId", "==", userId))),
      true
    );

    await seed();
    await test(
      "User cannot read their own attempt log",
      () => getDoc(doc(db(userId), "face_verification_attempts", "attempt-1")),
      false
    );

    await seed();
    await test(
      "Guest cannot read attempts",
      () => getDoc(doc(guest(), "face_verification_attempts", "attempt-1")),
      false
    );

    await seed();
    await test(
      "User cannot forge a passed attempt",
      () => addDoc(collection(db(userId), "face_verification_attempts"), {
        userId, outcome: "verified", passed: true, score: 0.99,
      }),
      false
    );

    await seed();
    await test(
      "User cannot delete their attempt history",
      () => deleteDoc(doc(db(userId), "face_verification_attempts", "attempt-1")),
      false
    );

    await seed();
    await test(
      "Admin cannot write attempts either (backend only)",
      () => updateDoc(doc(db(adminId), "face_verification_attempts", "attempt-1"),
        { outcome: "verified" }),
      false
    );

    // ------------------------------------------------------------------
    // face_verification_quota: admin read, no client writes
    // ------------------------------------------------------------------

    await seed();
    await test(
      "User cannot reset their daily attempt counter",
      () => updateDoc(doc(db(userId), "face_verification_quota", `${userId}_2026-11-23`),
        { count: 0 }),
      false
    );

    await seed();
    await test(
      "User cannot delete their daily attempt counter",
      () => deleteDoc(doc(db(userId), "face_verification_quota", `${userId}_2026-11-23`)),
      false
    );

    await seed();
    await test(
      "User cannot pre-create tomorrow's counter",
      () => setDoc(doc(db(userId), "face_verification_quota", `${userId}_2026-11-24`),
        { userId, day: "2026-11-24", count: -100 }),
      false
    );

    await seed();
    await test(
      "User cannot read the counter",
      () => getDoc(doc(db(userId), "face_verification_quota", `${userId}_2026-11-23`)),
      false
    );

    await seed();
    await test(
      "Admin can read the counter",
      () => getDoc(doc(db(adminId), "face_verification_quota", `${userId}_2026-11-23`)),
      true
    );

    // ------------------------------------------------------------------
    // face_verification_lockout and id_check_quota: backend only. No client,
    // not even a PRC admin, may read or write them.
    // ------------------------------------------------------------------

    for (const [name, collectionName, reset] of [
      ["face lockout", "face_verification_lockout", { failedAttempts: 0, lockedUntil: null }],
      ["ID lock", "id_check_lockout", { failedAttempts: 0, lockedUntil: null }],
      ["ID-check quota", "id_check_quota", { checks: [] }],
    ]) {
      for (const [who, uid] of [["User", userId], ["Another user", otherId], ["PRC admin", adminId]]) {
        await seed();
        await test(
          `${who} cannot read the ${name}`,
          () => getDoc(doc(db(uid), collectionName, userId)),
          false
        );
      }

      await seed();
      await test(
        `User cannot reset their ${name}`,
        () => updateDoc(doc(db(userId), collectionName, userId), reset),
        false
      );

      await seed();
      await test(
        `User cannot delete their ${name}`,
        () => deleteDoc(doc(db(userId), collectionName, userId)),
        false
      );

      await seed();
      await test(
        `PRC admin cannot change the ${name}`,
        () => updateDoc(doc(db(adminId), collectionName, userId), reset),
        false
      );

      await seed();
      await test(
        `User cannot create the ${name} of a new account`,
        () => setDoc(doc(db(otherId), collectionName, otherId), { userId: otherId, ...reset }),
        false
      );
    }

    // The passed-ID record (id_verifications/{uid}.identityCheck) is written
    // only by the backend: a forged one would skip ID verification.
    const forgedPass = {
      result: "match", passed: true, idNumberRead: true, idNumber: "1234567890123456",
      idImageUrl: `secure://image/blood_connect_private/${userId}/id_front/a.jpg`,
      profileKey: "forged",
    };
    await seed();
    await testEnv.withSecurityRulesDisabled((context) =>
      setDoc(doc(context.firestore(), "id_verifications", userId), {
        userId, status: "submitted", idType: "Philippine National ID (PhilSys)",
        frontIdImageUrl: forgedPass.idImageUrl,
        backIdImageUrl: `secure://image/blood_connect_private/${userId}/id_back/b.jpg`,
      }));
    await test(
      "User cannot write a passed-ID record onto their ID",
      () => updateDoc(doc(db(userId), "id_verifications", userId), { identityCheck: forgedPass }),
      false
    );
    await test(
      "PRC admin cannot write a passed-ID record either",
      () => updateDoc(doc(db(adminId), "id_verifications", userId), { identityCheck: forgedPass }),
      false
    );

    // ------------------------------------------------------------------
    // 2026-11-29: forging the passed-ID record. The face step trusts only
    // id_check_results/{uid} (no rule: backend only). The display copy on
    // id_verifications cannot be written by a client either.
    // ------------------------------------------------------------------
    const trustedPass = { ...forgedPass, userId, idFaceFound: true, idType: "Driver's License" };
    for (const [who, uid] of [["User", userId], ["Another user", otherId], ["PRC admin", adminId]]) {
      await seed();
      await testEnv.withSecurityRulesDisabled((context) =>
        setDoc(doc(context.firestore(), "id_check_results", userId), trustedPass));
      await test(
        `${who} cannot read the trusted ID-check result`,
        () => getDoc(doc(db(uid), "id_check_results", userId)),
        false
      );
      await test(
        `${who} cannot overwrite the trusted ID-check result`,
        () => setDoc(doc(db(uid), "id_check_results", userId), trustedPass),
        false
      );
      await test(
        `${who} cannot update the trusted ID-check result`,
        () => updateDoc(doc(db(uid), "id_check_results", userId), { passed: true }),
        false
      );
      await test(
        `${who} cannot delete the trusted ID-check result`,
        () => deleteDoc(doc(db(uid), "id_check_results", userId)),
        false
      );
    }
    await seed();
    await test(
      "User cannot create a trusted ID-check result for themselves",
      () => setDoc(doc(db(userId), "id_check_results", userId), trustedPass),
      false
    );
    await test(
      "User cannot list trusted ID-check results",
      () => getDocs(collection(db(userId), "id_check_results")),
      false
    );

    // Forging at create time: a brand-new ID submission carrying a passed
    // record is refused; the same submission without it is allowed.
    const newSubmission = {
      userId, status: "submitted", idType: "Driver's License",
      frontIdImageUrl: `secure://image/blood_connect_private/${userId}/id_front/a.jpg`,
      backIdImageUrl: `secure://image/blood_connect_private/${userId}/id_back/b.jpg`,
    };
    await seed();
    await test(
      "User cannot create an ID submission that carries a passed-ID record",
      () => setDoc(doc(db(userId), "id_verifications", userId),
        { ...newSubmission, identityCheck: forgedPass }),
      false
    );
    await seed();
    await test(
      "User can create the same ID submission without it",
      () => setDoc(doc(db(userId), "id_verifications", userId), newSubmission),
      true
    );

    // ------------------------------------------------------------------
    // 2026-11-29: the full name is locked once the account is verified
    // (only PRC may correct it); before that the owner may edit it.
    // ------------------------------------------------------------------
    async function seedVerified(verified) {
      await seed();
      await testEnv.withSecurityRulesDisabled((context) =>
        updateDoc(doc(context.firestore(), "users", userId), {
          fullName: "Test User", faceVerified: verified,
        }));
    }
    await seedVerified(false);
    await test(
      "Unverified owner can change their full name",
      () => updateDoc(doc(db(userId), "users", userId), { fullName: "Test M. User" }),
      true
    );
    await seedVerified(true);
    await test(
      "Verified owner cannot change their full name (update)",
      () => updateDoc(doc(db(userId), "users", userId), { fullName: "Someone Else" }),
      false
    );
    await seedVerified(true);
    await test(
      "Verified owner cannot change their full name (set with merge)",
      () => setDoc(doc(db(userId), "users", userId), { fullName: "Someone Else" }, { merge: true }),
      false
    );
    await seedVerified(true);
    await test(
      "Verified owner cannot remove their full name",
      () => updateDoc(doc(db(userId), "users", userId), { fullName: deleteField() }),
      false
    );
    await seedVerified(true);
    await test(
      "Verified owner cannot slip a name change into another edit",
      () => updateDoc(doc(db(userId), "users", userId),
        { phoneNumber: "09171234567", fullName: "Someone Else" }),
      false
    );
    await seedVerified(true);
    await test(
      "Verified owner can still edit other profile fields",
      () => updateDoc(doc(db(userId), "users", userId), { phoneNumber: "09171234567" }),
      true
    );
    await seedVerified(true);
    await test(
      "Verified owner may save the same name unchanged",
      () => updateDoc(doc(db(userId), "users", userId), { fullName: "Test User" }),
      true
    );
    await seedVerified(true);
    await test(
      "PRC admin can correct a verified user's name",
      () => updateDoc(doc(db(adminId), "users", userId), { fullName: "Test A. User" }),
      true
    );
    await seedVerified(true);
    await test(
      "Another user cannot change a verified user's name",
      () => updateDoc(doc(db(otherId), "users", userId), { fullName: "Someone Else" }),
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
