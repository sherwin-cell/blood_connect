const fs = require('fs');
const {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} = require('@firebase/rules-unit-testing');

async function main() {
  const testEnv = await initializeTestEnvironment({
    projectId: 'blood-connect-12ac2',
    firestore: {
      host: '127.0.0.1',
      port: 8080,
      rules: fs.readFileSync('firestore.rules', 'utf8'),
    },
  });

  try {
    await testEnv.clearFirestore();

    const userId = 'test-user-001';
    const otherUserId = 'test-user-002';
    const adminId = 'test-admin-001';

    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await db.collection('users').doc(userId).set({
        role: 'user',
        idVerificationStatus: 'unverified',
      });
      await db.collection('users').doc(otherUserId).set({ role: 'user' });
      await db.collection('users').doc(adminId).set({ role: 'admin' });
    });

    const userDb = testEnv.authenticatedContext(userId).firestore();
    const otherDb = testEnv.authenticatedContext(otherUserId).firestore();
    const adminDb = testEnv.authenticatedContext(adminId).firestore();
    const guestDb = testEnv.unauthenticatedContext().firestore();
    const doc = userDb.collection('id_verifications').doc(userId);

    const submission = {
      userId,
      submissionId: userId,
      status: 'submitted',
      validationStatus: 'not_checked',
      idType: 'Philippine National ID (PhilSys)',
      idNumber: '1234-5678-9012-3456',
      // Private uploads made through the backend (POST /api/files).
      frontIdImageUrl: `secure://image/blood_connect_private/${userId}/id_front/front1.jpg`,
      backIdImageUrl: `secure://image/blood_connect_private/${userId}/id_back/back1.png`,
    };

    console.log('TEST 1: Owner creates a one-time ID submission');
    await assertSucceeds(doc.set(submission));

    console.log('TEST 2: Owner reads saved ID');
    await assertSucceeds(doc.get());

    console.log('TEST 3: Admin reads submitted ID');
    await assertSucceeds(adminDb.collection('id_verifications').doc(userId).get());

    console.log('TEST 4: Other user cannot read ID');
    await assertFails(otherDb.collection('id_verifications').doc(userId).get());

    console.log('TEST 5: Unauthenticated user cannot read ID');
    await assertFails(guestDb.collection('id_verifications').doc(userId).get());

    console.log('TEST 6: Owner cannot overwrite saved ID');
    await assertFails(doc.set({ ...submission, idType: 'Other' }));

    console.log('TEST 7: Owner cannot update or self-approve');
    await assertFails(doc.update({ status: 'approved', verified: true }));

    console.log('TEST 8: Owner cannot delete saved ID once verified');
    await testEnv.withSecurityRulesDisabled((context) =>
      context.firestore().collection('users').doc(userId).update({ faceVerified: true }));
    await assertFails(doc.delete());
    await testEnv.withSecurityRulesDisabled((context) =>
      context.firestore().collection('users').doc(userId).update({ faceVerified: false }));

    // PRC sets the submission's status when it approves or rejects the
    // blood request it belongs to (admin portal, BloodRequestDetail); the
    // backend notifies the user from that change.
    console.log('TEST 9: Admin can approve or reject a submission');
    await assertSucceeds(adminDb.collection('id_verifications').doc(userId).update({ status: 'approved' }));

    console.log('TEST 10: Other user cannot change a submission');
    await assertFails(otherDb.collection('id_verifications').doc(userId).update({ status: 'rejected' }));

    console.log('TEST 11: Owner cannot create ID under another UID');
    await assertFails(userDb.collection('id_verifications').doc('not-my-uid').set({
      ...submission,
      submissionId: 'not-my-uid',
    }));

    // A valid submission for otherUserId, to vary one field at a time.
    const otherSubmission = {
      ...submission,
      userId: otherUserId,
      submissionId: otherUserId,
      frontIdImageUrl: `secure://image/blood_connect_private/${otherUserId}/id_front/f.jpg`,
      backIdImageUrl: `secure://image/blood_connect_private/${otherUserId}/id_back/b.jpg`,
    };
    const otherDoc = otherDb.collection('id_verifications').doc(otherUserId);

    console.log('TEST 12: Owner cannot create approved submission');
    await assertFails(otherDoc.set({ ...otherSubmission, status: 'approved' }));

    console.log('TEST 13: Owner cannot create submission missing back image');
    const { backIdImageUrl, ...incomplete } = otherSubmission;
    await assertFails(otherDoc.set(incomplete));

    console.log('TEST 13b: Public Cloudinary links are refused for ID photos');
    await assertFails(otherDoc.set({
      ...otherSubmission,
      frontIdImageUrl: 'https://res.cloudinary.com/dlk8chosr/image/upload/v1/front.jpg',
    }));

    console.log("TEST 13c: Another user's private ID photo is refused");
    await assertFails(otherDoc.set({
      ...otherSubmission,
      frontIdImageUrl: submission.frontIdImageUrl,
    }));

    console.log('TEST 13d: The front photo must be an id_front upload');
    await assertFails(otherDoc.set({
      ...otherSubmission,
      frontIdImageUrl: otherSubmission.backIdImageUrl,
    }));

    console.log('TEST 13f: The ID number is optional (the backend reads it from the photo)');
    const { idNumber, ...noNumber } = otherSubmission;
    await assertSucceeds(otherDoc.set(noNumber));
    await testEnv.withSecurityRulesDisabled((context) =>
      context.firestore().collection('id_verifications').doc(otherUserId).delete());

    console.log('TEST 13g: A malformed ID number (older app builds) is refused');
    await assertFails(otherDoc.set({ ...otherSubmission, idNumber: '12' }));
    await assertFails(otherDoc.set({ ...otherSubmission, idNumber: '1234/5678' }));

    console.log('TEST 13h: The app cannot write the backend identity check');
    await assertFails(otherDoc.set({
      ...otherSubmission,
      identityCheck: { result: 'match', passed: true },
    }));

    console.log('TEST 13e: A valid private submission is accepted');
    await assertSucceeds(otherDoc.set(otherSubmission));

    console.log('TEST 14: Owner cannot change account approval status');
    await assertFails(userDb.collection('users').doc(userId).update({
      idVerificationStatus: 'approved',
    }));

    console.log('TEST 15: Unverified owner can withdraw their ID to send another');
    await assertSucceeds(otherDoc.delete());
    await assertFails(userDb.collection('id_verifications').doc(otherUserId).delete());

    console.log('TEST 16: Only PRC can read the ID registry; nobody writes it');
    const registry = (db) => db.collection('id_registry').doc('abc123');
    await testEnv.withSecurityRulesDisabled((context) =>
      registry(context.firestore()).set({ userId: otherUserId }));
    await assertFails(registry(userDb).get());
    await assertFails(registry(otherDb).get());
    await assertSucceeds(registry(adminDb).get());
    await assertFails(registry(userDb).set({ userId }));
    await assertFails(registry(otherDb).delete());
    await assertFails(registry(adminDb).set({ userId }));

    console.log('TEST 17: The full name is locked once verified');
    const profile = userDb.collection('users').doc(userId);
    await assertSucceeds(profile.update({ fullName: 'Juan Dela Cruz' }));
    await testEnv.withSecurityRulesDisabled((context) =>
      context.firestore().collection('users').doc(userId).update({ faceVerified: true }));
    await assertFails(profile.update({ fullName: 'Someone Else' }));
    await assertSucceeds(profile.update({ phoneNumber: '09171234567' }));
    await assertSucceeds(adminDb.collection('users').doc(userId).update({ fullName: 'Juan D. Cruz' }));

    // Unreadable ID: the user retakes the photo and resubmits. Resubmitting
    // must never produce a verified account; only the backend verifies.
    const retakerId = 'test-user-003';
    await testEnv.withSecurityRulesDisabled((context) =>
      context.firestore().collection('users').doc(retakerId).set({ role: 'user' }));
    const retakerDb = testEnv.authenticatedContext(retakerId).firestore();
    const retakerDoc = retakerDb.collection('id_verifications').doc(retakerId);
    const retakerSubmission = (photo) => ({
      userId: retakerId,
      submissionId: retakerId,
      status: 'submitted',
      validationStatus: 'not_checked',
      idType: 'Philippine National ID (PhilSys)',
      frontIdImageUrl: `secure://image/blood_connect_private/${retakerId}/id_front/${photo}.jpg`,
      backIdImageUrl: `secure://image/blood_connect_private/${retakerId}/id_back/${photo}.jpg`,
    });
    await assertSucceeds(retakerDoc.set(retakerSubmission('blurry')));

    console.log('TEST 18: An unverified user withdraws an unreadable ID and resubmits a clearer one');
    await assertSucceeds(retakerDoc.delete());
    await assertSucceeds(retakerDoc.set(retakerSubmission('clear')));

    console.log('TEST 18b: A resubmission cannot arrive approved or with a passed identity check');
    await assertSucceeds(retakerDoc.delete());
    await assertFails(retakerDoc.set({ ...retakerSubmission('clear2'), status: 'approved' }));
    await assertFails(retakerDoc.set({
      ...retakerSubmission('clear2'),
      identityCheck: { passed: true, result: 'match', idNumberRead: true },
    }));
    await assertSucceeds(retakerDoc.set(retakerSubmission('clear2')));

    console.log('TEST 18c: Resubmitting does not let the user mark themselves verified');
    const retakerProfile = retakerDb.collection('users').doc(retakerId);
    await assertFails(retakerProfile.update({ faceVerified: true }));
    await assertFails(retakerProfile.update({ verificationStatus: 'verified' }));
    await assertFails(retakerProfile.update({
      faceVerification: { result: 'verified', method: 'automatic' },
    }));

    console.log('TEST 18d: The user cannot edit the saved submission in place');
    await assertFails(retakerDoc.update({
      frontIdImageUrl: `secure://image/blood_connect_private/${retakerId}/id_front/other.jpg`,
    }));
    await assertFails(retakerDoc.update({ status: 'approved' }));

    // Labelled tests above; the suite stops at the first failed assertion.
    console.log('\nALL ONE-TIME ID SECURITY TESTS PASSED');
  } finally {
    await testEnv.cleanup();
  }
}

main().catch((error) => {
  console.error('TEST FAILED:', error);
  process.exitCode = 1;
});
