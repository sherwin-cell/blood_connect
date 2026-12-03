// Security rules tests for donation records (Official Workflow §3.4-§3.6):
// PRC records donations and their availability; the donor reads only their
// own; requesters and other users never read them. The donor can never set
// their own PRC-confirmed blood type.
//
// Run against the Firestore emulator (requires Java 21):
//   firebase emulators:exec --only firestore "node tests/firestore/donations-rules.test.cjs"

const fs = require("node:fs");
const path = require("node:path");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, getDoc, getDocs, setDoc, updateDoc, collection, query, where } = require("firebase/firestore");

const PROJECT_ID = "blood-connect-12ac2";
const RULES_PATH = path.join(__dirname, "..", "..", "firestore.rules");

async function main() {
  const testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { host: "127.0.0.1", port: 8080, rules: fs.readFileSync(RULES_PATH, "utf8") },
  });

  const donor = "dn-donor";
  const other = "dn-other";
  const admin = "dn-admin";
  const donationId = `${donor}_2026-12-08`;
  let passed = 0;
  let failed = 0;
  async function test(name, operation, shouldSucceed) {
    try {
      if (shouldSucceed) await assertSucceeds(operation());
      else await assertFails(operation());
      console.log(`PASS: ${name}`);
      passed++;
    } catch (error) {
      console.error(`FAIL: ${name}`);
      console.error(error.message);
      failed++;
    }
  }

  try {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "users", donor), { uid: donor, role: "user", firstName: "Pedro" });
      await setDoc(doc(db, "users", other), { uid: other, role: "user" });
      await setDoc(doc(db, "users", admin), { uid: admin, role: "admin" });
      await setDoc(doc(db, "donations", donationId), {
        donorId: donor,
        userId: donor,
        confirmedBloodType: "O+",
        collectionDate: "2026-12-08",
        units: 1,
        availabilityStatus: "pending_lab",
      });
    });

    const as = (uid) => testEnv.authenticatedContext(uid).firestore();
    const donation = (db) => doc(db, "donations", donationId);

    await test("The donor reads their own donation", () => getDoc(donation(as(donor))), true);
    await test("Another user cannot read it", () => getDoc(donation(as(other))), false);
    await test("Signed-out users cannot read it", () => getDoc(donation(testEnv.unauthenticatedContext().firestore())), false);
    await test("PRC reads it", () => getDoc(donation(as(admin))), true);
    await test("The donor cannot mark their donation available", () => updateDoc(donation(as(donor)), { availabilityStatus: "available" }), false);
    await test("The donor cannot create a donation", () => setDoc(doc(as(donor), "donations", `${donor}_2026-12-09`), { donorId: donor, userId: donor }), false);
    await test("PRC marks it available after the lab", () => updateDoc(donation(as(admin)), { availabilityStatus: "available" }), true);
    await test("PRC records a new donation", () => setDoc(doc(as(admin), "donations", `${donor}_2027-03-10`), { donorId: donor, userId: donor, units: 1 }), true);
    await test("The donor cannot set their own confirmed blood type", () => updateDoc(doc(as(donor), "users", donor), { confirmedBloodType: "AB-" }), false);
    const listOwn = (uid, owner) =>
      getDocs(query(collection(as(uid), "donations"), where("userId", "==", owner), where("availabilityStatus", "==", "available")));
    await test("The donor lists their own available donations (app Blood Requests)", () => listOwn(donor, donor), true);
    await test("Another user cannot list someone else's donations", () => listOwn(other, donor), false);
    await test("The donor can still edit their own profile", () => updateDoc(doc(as(donor), "users", donor), { firstName: "Pedro Jr" }), true);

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
