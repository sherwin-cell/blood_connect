// Security rules tests for PRC's donor matching authorization (Official
// Workflow §2.2 B, §4.1 #4).
//
// - Approving a request does not open it to donors: PRC authorizes donor
//   matching, which the admin portal reflects in request_summaries
//   .acceptingOffers. A donor cannot respond while it is false.
// - Summaries written before the field existed stay open (legacy).
// - Only PRC writes blood_requests.donorMatching; the requester cannot.
//
// Run against the Firestore emulator (requires Java 21):
//   firebase emulators:exec --only firestore "node tests/firestore/donor-matching-rules.test.cjs"

const fs = require("node:fs");
const path = require("node:path");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, setDoc, updateDoc, addDoc, collection, serverTimestamp } = require("firebase/firestore");

const PROJECT_ID = "blood-connect-12ac2";
const RULES_PATH = path.join(__dirname, "..", "..", "firestore.rules");

async function main() {
  const testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { host: "127.0.0.1", port: 8080, rules: fs.readFileSync(RULES_PATH, "utf8") },
  });

  const requester = "dm-requester";
  const donor = "dm-donor";
  const admin = "dm-admin";
  const requestId = "dm-request-1";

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

  async function seed(summaryExtra) {
    await testEnv.clearFirestore();
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, "users", admin), { uid: admin, role: "admin" });
      for (const uid of [requester, donor]) await setDoc(doc(db, "users", uid), { uid, role: "user" });
      await setDoc(doc(db, "donors", donor), {
        userId: donor,
        bloodType: "O+",
        donorStatus: "approved",
        isDonor: true,
        isAvailableForDonation: true,
        nextEligibleDonationDate: "2025-01-15",
        fullName: "Donor",
        mobileNo: "09170000000",
        eligibilityAnswers: { 1: false },
      });
      await setDoc(doc(db, "blood_requests", requestId), {
        userId: requester,
        requesterId: requester,
        status: "active",
        bloodType: "O+",
        hospitalName: "Sorsogon Provincial Hospital",
        donorMatching: { status: "not_authorized" },
      });
      await setDoc(doc(db, "request_summaries", requestId), {
        requestId,
        status: "active",
        bloodType: "O+",
        ...summaryExtra,
      });
    });
  }

  const db = (uid) => testEnv.authenticatedContext(uid).firestore();
  const offer = () =>
    addDoc(collection(db(donor), "blood_requests", requestId, "offers"), {
      requestId,
      donorId: donor,
      donorBloodType: "O+",
      status: "pending",
      createdAt: serverTimestamp(),
    });

  try {
    await seed({ acceptingOffers: false });
    await test("Donor cannot respond before PRC authorizes donor matching", offer, false);

    await seed({ acceptingOffers: true });
    await test("Even after PRC authorized matching, offers come only from the backend", offer, false);

    await seed({});
    await test("Legacy summary: offers still come only from the backend", offer, false);

    await seed({ acceptingOffers: false });
    await test(
      "Requester cannot authorize donor matching themselves",
      () => updateDoc(doc(db(requester), "blood_requests", requestId), { donorMatching: { status: "authorized", units: 3 } }),
      false
    );
    await test(
      "Requester cannot open the summary to donors",
      () => updateDoc(doc(db(requester), "request_summaries", requestId), { acceptingOffers: true }),
      false
    );
    await test(
      "PRC authorizes donor matching",
      () =>
        updateDoc(doc(db(admin), "blood_requests", requestId), {
          donorMatching: { status: "authorized", units: 2, authorizedBy: admin },
          updatedAt: serverTimestamp(),
        }),
      true
    );
    await test(
      "PRC opens the summary to donors",
      () => updateDoc(doc(db(admin), "request_summaries", requestId), { acceptingOffers: true, outstandingUnits: 2 }),
      true
    );

    // PRC's review of the attached ID stays on the request (§9, D16).
    await seed({ acceptingOffers: false });
    await testEnv.withSecurityRulesDisabled((context) =>
      updateDoc(doc(context.firestore(), "blood_requests", requestId), {
        idVerification: { idType: "UMID", frontIdImageUrl: "secure://x" },
      })
    );
    await test(
      "Requester cannot fake PRC's ID review",
      () => updateDoc(doc(db(requester), "blood_requests", requestId), { "idVerification.prcReview": { result: "matches" } }),
      false
    );
    await test(
      "Requester cannot change the attached ID after submitting",
      () => updateDoc(doc(db(requester), "blood_requests", requestId), { "idVerification.idType": "Passport" }),
      false
    );
    await test(
      "PRC records its ID review on the request",
      () =>
        updateDoc(doc(db(admin), "blood_requests", requestId), {
          "idVerification.prcReview": { result: "matches", reviewedBy: admin },
        }),
      true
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
