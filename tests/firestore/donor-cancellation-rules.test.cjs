// Security rules tests for donor application cancellation (Official
// Workflow §3.2, W12): the applicant asks with a reason, PRC confirms or
// declines, and the applicant may apply again only if PRC allows it.
//
// Run against the Firestore emulator (requires Java 21):
//   firebase emulators:exec --only firestore "node tests/firestore/donor-cancellation-rules.test.cjs"

const fs = require("node:fs");
const path = require("node:path");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, setDoc, updateDoc, serverTimestamp } = require("firebase/firestore");

const PROJECT_ID = "blood-connect-12ac2";
const RULES_PATH = path.join(__dirname, "..", "..", "firestore.rules");

async function main() {
  const testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { host: "127.0.0.1", port: 8080, rules: fs.readFileSync(RULES_PATH, "utf8") },
  });

  const donor = "dc-donor";
  const other = "dc-other";
  const admin = "dc-admin";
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

  async function seed(status, extra = {}) {
    await testEnv.clearFirestore();
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "users", admin), { uid: admin, role: "admin" });
      await setDoc(doc(db, "users", donor), { uid: donor, role: "user" });
      await setDoc(doc(db, "donors", donor), {
        userId: donor,
        bloodType: "O+",
        applicationId: "app-1",
        applicationStatus: status,
        donorStatus: status,
        status,
        ...extra,
      });
    });
  }

  const db = (uid) => testEnv.authenticatedContext(uid).firestore();
  const ask = (uid, fields = {}) =>
    updateDoc(doc(db(uid), "donors", donor), {
      applicationStatus: "cancellation_requested",
      donorStatus: "cancellation_requested",
      status: "cancellation_requested",
      cancellationRequest: {
        reason: "I moved outside Sorsogon.",
        requestedAt: serverTimestamp(),
        requestedBy: uid,
        status: "pending",
        previousStatus: fields.previousStatus ?? "approved",
        ...(fields.request || {}),
      },
      updatedAt: serverTimestamp(),
      ...(fields.extra || {}),
    });

  try {
    await seed("approved");
    await test("Applicant asks to cancel an approved application", () => ask(donor), true);

    await seed("pending");
    await test("Applicant asks to cancel a pending application", () => ask(donor, { previousStatus: "pending" }), true);

    await seed("approved");
    await test("A reason is required", () => ask(donor, { request: { reason: "  " } }), false);
    await test("previousStatus must be the current status", () => ask(donor, { previousStatus: "pending" }), false);
    await test("Applicant cannot mark it approved or decided", () => ask(donor, { request: { status: "approved" } }), false);
    await test("Applicant cannot change other fields at the same time",
      () => ask(donor, { extra: { bloodType: "AB-" } }), false);
    await test("Applicant cannot cancel it directly",
      () => updateDoc(doc(db(donor), "donors", donor), { applicationStatus: "cancelled", donorStatus: "cancelled" }), false);
    await test("Another user cannot ask on the applicant's behalf", () => ask(other), false);

    await seed("rejected");
    await test("A rejected application cannot be cancelled", () => ask(donor, { previousStatus: "rejected" }), false);

    await seed("approved", { isDonor: true, donorActivationStatus: "active" });
    await test("An active donor (screened and collected) cannot cancel the application", () => ask(donor), false);

    await seed("cancellation_requested", {
      cancellationRequest: { reason: "x", status: "pending", previousStatus: "approved" },
    });
    await test("PRC confirms the cancellation",
      () => updateDoc(doc(db(admin), "donors", donor), {
        applicationStatus: "cancelled", donorStatus: "cancelled", status: "cancelled",
        "cancellationRequest.status": "approved", reapplicationAllowed: true,
      }), true);

    // Applying again after PRC cancelled it and allowed reapplication.
    await seed("cancelled", { reapplicationAllowed: true });
    await test("Applicant may record the cancelled application in History",
      () => setDoc(doc(db(donor), "donors", donor, "application_history", "app-1"), { applicationId: "app-1", applicationStatus: "cancelled" }), true);
    await seed("cancelled", { reapplicationAllowed: false });
    await test("Not when PRC did not allow reapplication",
      () => setDoc(doc(db(donor), "donors", donor, "application_history", "app-1"), { applicationId: "app-1" }), false);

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
