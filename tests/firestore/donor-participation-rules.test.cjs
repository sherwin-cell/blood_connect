// Security rules tests for an active donor who does not want to donate:
// "Pause donating" (their own choice) and "Stop being a donor" (PRC
// confirms). While paused, or while a stop request is pending, the donor
// cannot respond to blood requests.
//
// Run against the Firestore emulator (requires Java 21):
//   firebase emulators:exec --only firestore "node tests/firestore/donor-participation-rules.test.cjs"

const fs = require("node:fs");
const path = require("node:path");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, setDoc, updateDoc, addDoc, collection, serverTimestamp, Timestamp } = require("firebase/firestore");

const PROJECT_ID = "blood-connect-12ac2";
const RULES_PATH = path.join(__dirname, "..", "..", "firestore.rules");

async function main() {
  const testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { host: "127.0.0.1", port: 8080, rules: fs.readFileSync(RULES_PATH, "utf8") },
  });

  const donor = "dp-donor";
  const requester = "dp-requester";
  const requestId = "dp-request";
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

  const inDays = (days) => Timestamp.fromMillis(Date.now() + days * 86400000);

  async function seed(extra = {}, { active = true } = {}) {
    await testEnv.clearFirestore();
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      for (const uid of [donor, requester]) await setDoc(doc(db, "users", uid), { uid, role: "user" });
      await setDoc(doc(db, "donors", donor), {
        userId: donor,
        bloodType: "O+",
        applicationStatus: "approved",
        donorStatus: "approved",
        isDonor: active,
        donorActivationStatus: active ? "active" : "",
        isAvailableForDonation: active,
        nextEligibleDonationDate: "2025-01-15",
        ...extra,
      });
      await setDoc(doc(db, "blood_requests", requestId), { userId: requester, requesterId: requester, status: "approved", bloodType: "O+" });
      await setDoc(doc(db, "request_summaries", requestId), { requestId, status: "approved", bloodType: "O+", acceptingOffers: true });
    });
  }

  const db = (uid) => testEnv.authenticatedContext(uid).firestore();
  const pause = (fields) =>
    updateDoc(doc(db(donor), "donors", donor), { donorPause: { paused: true, since: serverTimestamp(), until: null, ...fields }, updatedAt: serverTimestamp() });
  const askStop = (fields = {}) =>
    updateDoc(doc(db(donor), "donors", donor), {
      withdrawalRequest: { reason: "I no longer want to donate blood.", requestedAt: serverTimestamp(), requestedBy: donor, status: "pending", ...fields },
      updatedAt: serverTimestamp(),
    });
  const offer = () =>
    addDoc(collection(db(donor), "blood_requests", requestId, "offers"), {
      requestId,
      donorId: donor,
      donorBloodType: "O+",
      status: "pending",
      createdAt: serverTimestamp(),
    });

  try {
    await seed();
    await test("An active donor cannot create an offer directly (backend only)", offer, false);
    await test("Active donor pauses until they resume", () => pause({}), true);
    await seed();
    await test("Active donor pauses for 30 days", () => pause({ until: inDays(30) }), true);
    await test("A pause cannot end in the past", () => pause({ until: inDays(-1) }), false);
    await test("Pausing cannot change other fields",
      () => updateDoc(doc(db(donor), "donors", donor), { donorPause: { paused: true, since: serverTimestamp(), until: null }, isAvailableForDonation: true, bloodType: "AB-" }), false);
    await test("Another user cannot pause the donor",
      () => updateDoc(doc(db(requester), "donors", donor), { donorPause: { paused: true, since: serverTimestamp(), until: null } }), false);

    await seed({ donorPause: { paused: true, since: Timestamp.now(), until: null } });
    await test("A paused donor cannot respond", offer, false);
    await test("The donor resumes",
      () => updateDoc(doc(db(donor), "donors", donor), { donorPause: { paused: false, since: serverTimestamp(), until: null }, updatedAt: serverTimestamp() }), true);

    await seed({ donorPause: { paused: true, since: Timestamp.now(), until: inDays(-2) } });
    await test("After a pause, offers still come only from the backend", offer, false);

    await seed({}, { active: false });
    await test("A donor who is not active yet cannot pause", () => pause({}), false);
    await test("Nor ask to stop being a donor", () => askStop(), false);

    await seed();
    await test("Active donor asks to stop being a donor", () => askStop(), true);
    await test("A reason is required", () => askStop({ reason: " " }), false);
    await test("The donor cannot mark it approved", () => askStop({ status: "approved" }), false);

    await seed({ withdrawalRequest: { reason: "x", status: "pending" } });
    await test("Cannot ask again while PRC reviews", () => askStop(), false);
    await test("A donor waiting to stop cannot respond", offer, false);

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
