// Security rules tests for previous donor applications (Official Workflow
// §3.2): PRC keeps a copy of each application it closes; the applicant reads
// only their own; nobody but PRC writes, and nobody changes a copy.
//
// Run against the Firestore emulator (requires Java 21):
//   firebase emulators:exec --only firestore "node tests/firestore/donor-application-history-rules.test.cjs"

const fs = require("node:fs");
const path = require("node:path");
const { initializeTestEnvironment, assertSucceeds, assertFails } = require("@firebase/rules-unit-testing");
const { doc, getDoc, getDocs, setDoc, updateDoc, deleteDoc, collection, query, where } = require("firebase/firestore");

const PROJECT_ID = "blood-connect-12ac2";
const RULES_PATH = path.join(__dirname, "..", "..", "firestore.rules");

async function main() {
  const testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { host: "127.0.0.1", port: 8080, rules: fs.readFileSync(RULES_PATH, "utf8") },
  });

  const applicant = "ah-applicant";
  const other = "ah-other";
  const admin = "ah-admin";
  const entryId = `${applicant}_1764720000000`;
  const entry = { userId: applicant, outcome: "rejected", reason: "Low hemoglobin.", reapplicationAllowed: true, applicationKey: "1764720000000" };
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
      await setDoc(doc(db, "users", applicant), { uid: applicant, role: "user" });
      await setDoc(doc(db, "users", other), { uid: other, role: "user" });
      await setDoc(doc(db, "users", admin), { uid: admin, role: "admin" });
      await setDoc(doc(db, "donor_application_history", entryId), entry);
    });

    const as = (uid) => testEnv.authenticatedContext(uid).firestore();
    const ref = (db, id = entryId) => doc(db, "donor_application_history", id);
    const mine = (db, uid) => query(collection(db, "donor_application_history"), where("userId", "==", uid));

    await test("applicant reads their own previous application", () => getDoc(ref(as(applicant))), true);
    await test("applicant lists their own previous applications", () => getDocs(mine(as(applicant), applicant)), true);
    await test("another user cannot read it", () => getDoc(ref(as(other))), false);
    await test("another user cannot list someone else's", () => getDocs(mine(as(other), applicant)), false);
    await test("signed-out user cannot read it", () => getDoc(ref(testEnv.unauthenticatedContext().firestore())), false);
    await test("PRC reads it", () => getDoc(ref(as(admin))), true);
    await test("applicant cannot create a copy", () => setDoc(ref(as(applicant), `${applicant}_1`), { ...entry, applicationKey: "1" }), false);
    await test("applicant cannot change the outcome", () => updateDoc(ref(as(applicant)), { outcome: "cancelled", reapplicationAllowed: true }), false);
    await test("applicant cannot delete it", () => deleteDoc(ref(as(applicant))), false);
    await test("PRC creates a copy", () => setDoc(ref(as(admin), `${applicant}_2`), { ...entry, applicationKey: "2" }), true);
    await test("PRC cannot change a copy", () => updateDoc(ref(as(admin)), { reason: "Edited." }), false);
  } finally {
    await testEnv.cleanup();
  }

  console.log(`\n${passed} passed, ${failed} failed`);
  if (failed > 0) process.exit(1);
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
