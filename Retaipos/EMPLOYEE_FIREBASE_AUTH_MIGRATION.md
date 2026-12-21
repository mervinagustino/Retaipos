# Paglipat ng employee passwords sa Firebase Authentication

**May-akda:** Manus AI

Maililipat ang employee accounts nang hindi agad inaalis ang lumang login kung i-deploy muna ang bagong Auth flow, panatilihin ang legacy path para sa hindi pa naililipat na empleyado, at ilipat ang bawat account sa server-side function bago burahin ang plaintext. Sa kasalukuyang POS, kailangang palitan din ang password check sa `signIn`, `unlockPos`, at `authorizeRefund`; kung aalisin agad ang `password`, maaaring hindi na makapasok ang staff o makapag-unlock/makapag-apruba ng refund.

## Ano ang kailangang ayusin sa kasalukuyang project

Sa `lib/main.dart`, isinusulat ng `Employee.toJson()` ang `password`, at binabasa rin ito ng `Employee.fromJson()`. Ang employee sign-in ay nagko-compare ng username/email at password sa lokal na `employees` list. Ang Firebase Auth helper ay kasalukuyang nagla-login gamit ang email at password, pero ang kasunod na account resolution ay hindi pa naghahanap ng employee membership ayon sa Firebase UID.

Ginagamit din ang `Employee.password` bilang PIN sa `unlockPos()` at sa PIN path ng `authorizeRefund()`. Ihiwalay ang account password sa POS PIN bago alisin ang plaintext. Tukuyin din kung paano gagana ang mabilis na PIN/RFID unlock kapag offline; hindi nito awtomatikong mapapalitan ang Firebase Auth password.

Ang store-registration code ay naglalagay ng iisang hardcoded password na `Cashier123!` sa bagong cashier. Itigil ang paglikha ng shared default credential. Ituring ang mga account na mayroon na nito bilang kailangang mag-reset ng password, hindi bilang ordinaryong password na ligtas panatilihin.

Mayroon ding broad rule na `match /stores/{storeId}/{subcollection}/{documentId}` na nagpapahintulot ng store-wide reads at writes. Sa Firestore, pinagsasama ang magkakapatong na `allow` rules gamit ang OR. Hindi mababawi ng mas makitid na `allow: if false` ang pahintulot na ibinigay ng broad rule.[3]

## Staged migration na walang biglaang lockout

### 1. Gumawa ng backup at itigil ang pagdaragdag ng bagong plaintext

Bago baguhin ang Auth o Firestore, gumawa ng backup na naa-access lang ng administrator. Huwag ilagay ang employee passwords sa CSV, support ticket, client logs, o email. I-freeze ang employee account edits habang tumatakbo ang migration batch para hindi magbago ang email o password sa gitna ng paglikha ng Auth account.

Baguhin ang registration flow para wala nang `Cashier123!`. Para sa bagong employee, gumawa ng Firebase Auth account sa server at magpadala ng password-reset o invitation link sa beripikadong email address. Ang Admin SDK ay maaaring lumikha at mag-update ng Auth users, pero kailangang manatili sa trusted server code.[2]

### 2. Ihanda ang bawat employee record

Bawat employee ay kailangang magkaroon ng email na kontrolado niya, tamang `assignedStoreId`, natatanging employee ID, at umiiral na role sa `/stores/{storeId}/roles`. I-normalize ang email sa lowercase at ayusin ang duplicate o maling email bago magsimula.

Para sa username-only na account, huwag gumawa ng pekeng email gaya ng `username@example.invalid`. Kumuha ng beripikadong email o gumamit ng hiwalay na identity-verification at password-reset process. Kung mas maikli sa anim na character ang lumang password, huwag itong paikliin, dagdagan, o isulat sa log. Hindi ito tatanggapin ng sample function; ayusin ito sa reset flow habang gumagana pa ang legacy login.

Ang mga cashier na gumagamit ng `Cashier123!` ay kailangang mag-reset sa indibidwal na password. Hindi sila imi-migrate ng sample function gamit ang shared default. Magpadala ng reset link sa email na napatunayang pag-aari ng empleyado.[8]

### 3. Ihanda ang secure membership records

Gumamit ng server-managed membership para malaman ng app ang store at role ng nakalog-in na UID. Ang sample ay gumagamit ng:

- `/stores/{storeId}/members/{firebaseUid}` bilang membership at permission snapshot;
- `/user_memberships/{firebaseUid}` bilang lookup ng sariling memberships pagkatapos mag-sign in;
- `/employee_auth_migrations/{firebaseUid}` bilang server-only migration journal.

Bago i-deploy ang function, gumawa ng membership para sa may-ari o manager na gagamit nito. Dapat tumugma ang document ID sa napatunayang Firebase Auth UID. Itakda ang `active: true` at `permissions` na may `EMPLOYEE_CASHIERS` o `ALL`. Huwag hayaang magtakda o magbago ng membership ang Flutter client.

Kinokopya ng sample ang `permissions` mula sa iisang role document na ang `name` ay eksaktong katumbas ng `employee.role`. I-secure muna ang `roles` collection laban sa hindi awtorisadong writes. Kapag binago ang role permissions, kailangang i-update rin ng trusted server flow ang membership snapshots.

### 4. I-deploy muna ang app na may dalawang landas ng login

I-release ang app update bago piliting gumamit ng Firebase Auth ang lahat. Para sa record na wala pang `authUid`, pansamantalang gumamit ng lumang login. Para sa record na may `authUid`, mag-login gamit ang Firebase Auth at huwag bumalik sa plaintext check kapag pumalya ang Auth login. Pinipigilan nito ang legacy password na maging bypass pagkatapos ng migration.

Pagkatapos ng matagumpay na Firebase sign-in, hanapin ang `/user_memberships/{uid}` gamit ang kasalukuyang Firebase UID. Piliin ang membership para sa POS branch o terminal, tiyaking `active == true`, at kunin dito ang employee ID, store ID, role, at permissions. Itakda ang app session sa employee record; huwag hanapin ang employee sa pamamagitan lang ng email at huwag magtiwala sa `role` na ipinasa ng client.

Itinatakda ng sample ang `emailVerified: false`. Hindi patunay ng email ownership ang address na nasa lumang Firestore record. Pagkatapos ng unang sign-in, magpadala ng verification email at huwag payagan ang POS data access hangga't hindi verified ang email. Sa rules, suriin ang `request.auth.token.email_verified`; basahin muli o i-refresh ang ID token matapos ma-verify.[2]

Panatilihing magkahiwalay ang account login at POS unlock. Bago burahin ang lumang `password` field, palitan ang `unlockPos()` at refund authorization ng angkop na PIN/RFID verification. Kung server-side ang PIN/RFID verification, ipa-check ito sa trusted Cloud Function. Kung kailangan ang offline unlock, magtakda ng hiwalay na device-bound offline policy at subukan ito; huwag itago ang Firebase password sa local preferences.

### 5. Ilipat ang mga account nang paisa-isa

Tawagin ang callable function mula sa authenticated manager session para sa bawat employee. Tinitiyak ng function na manager ang tumawag, kabilang sa store ang employee, pareho ang UID/email sa migration journal, at walang umiiral na Firebase account na basta ikakabit sa employee.

Pagkatapos ng matagumpay na tawag, subukan ang aktuwal na Firebase sign-in gamit ang employee account. Tiyakin na nakikita nito ang tamang branch, POS terminal, role permissions, sales path, at account recovery. Huwag ituring na kumpleto ang migration dahil lang may Auth user record.

### 6. Ipatupad ang makitid na Firestore rules

I-deploy ang bagong rules matapos mapatunayan ang mga app query na kailangan ng POS. Alisin ang broad store subcollection wildcard; saka ilagay ang partikular na rules para sa employees, roles, members, products, sales, inventory at iba pang koleksiyon. Ang Firestore Rules ay hindi field-level filter. Kung mababasa ng client ang isang document, mababasa nito ang lahat ng fields nito.[4]

### 7. Burahin ang plaintext pagkatapos ng cutover

Kapag lahat ng active employee accounts ay migrated, na-update ang lahat ng POS device, at napalitan ang login/PIN/refund code paths, alisin ang `password` sa Firestore employee documents at sa `Employee.toJson()`. Alisin din ang pag-parse nito sa `Employee.fromJson()`. Panatilihing walang password sa sync payload, cache, debug output, at backups na hindi kailangan.

Hindi sapat ang pagtatago ng field sa UI. Hindi kayang itago ng Firestore Rules ang iisang field sa loob ng document. Pagkatapos ng cutover, manatili lang ang data na kailangan ng employee directory at POS session.

## Sample Cloud Function v2

Ito ay callable function para sa isang employee kada tawag. Gumagamit ito ng Firebase Admin SDK, deterministic UID, App Check, manager membership, role-permission snapshot, email-conflict check, at server-only migration journal. Hindi ito tumatanggap ng password mula sa client, at hindi nito ibinabalik o nilolog ang password. Ang callable request ay may Firebase Auth context; maaari ring ipatupad ang App Check sa function options.[1][7]

Ilagay ang code sa `functions/index.js`. Patakbuhin ang `firebase init functions` sa project kung saan idadagdag ang Functions config; kasalukuyang Firestore-only ang `firebase.json` ng Retail POS. Gamitin ang Node runtime na inirerekomenda ng Firebase CLI at dependencies na ginagawa nito. I-enable ang Firebase Authentication Email/Password provider at App Check para sa Android app bago subukan ang function.[9]

```js
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const logger = require('firebase-functions/logger');
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { createHash } = require('node:crypto');

initializeApp();
const db = getFirestore();
const auth = getAuth();

function checkedId(value, label) {
  if (
    typeof value !== 'string' ||
    value.length < 1 ||
    value.length > 128 ||
    value.includes('/')
  ) {
    throw new HttpsError('invalid-argument', `Invalid ${label}.`);
  }
  return value;
}

function uidFor(storeId, employeeId) {
  const digest = createHash('sha256')
    .update(`${storeId}\0${employeeId}`)
    .digest('hex');
  return `emp_${digest}`;
}

function normalizedEmail(value) {
  return typeof value === 'string' ? value.trim().toLowerCase() : '';
}

async function requireEmployeeManager(uid, storeId) {
  const ref = db.doc(`stores/${storeId}/members/${uid}`);
  const snap = await ref.get();
  if (!snap.exists) {
    throw new HttpsError('permission-denied', 'Manager access required.');
  }

  const member = snap.data();
  const permissions = Array.isArray(member.permissions)
    ? member.permissions
    : [];
  const isManager =
    member.active === true &&
    (['owner', 'admin'].includes(String(member.role || '').toLowerCase()) ||
      permissions.includes('EMPLOYEE_CASHIERS') ||
      permissions.includes('ALL'));

  if (!isManager) {
    throw new HttpsError('permission-denied', 'Manager access required.');
  }
}

async function userByEmailOrUid(uid, email) {
  let byEmail = null;
  let byUid = null;

  try {
    byEmail = await auth.getUserByEmail(email);
  } catch (error) {
    if (error.code !== 'auth/user-not-found') throw error;
  }

  try {
    byUid = await auth.getUser(uid);
  } catch (error) {
    if (error.code !== 'auth/user-not-found') throw error;
  }

  if (byEmail && byEmail.uid !== uid) {
    throw new HttpsError(
      'already-exists',
      'This email is linked to a different Firebase account. Resolve it manually.'
    );
  }
  if (byUid && normalizedEmail(byUid.email) !== email) {
    throw new HttpsError(
      'already-exists',
      'The migration UID is linked to a different email. Resolve it manually.'
    );
  }
  if (byEmail && byUid && byEmail.uid !== byUid.uid) {
    throw new HttpsError('already-exists', 'Auth account conflict.');
  }

  return byUid || byEmail;
}

async function findRole(storeId, roleName) {
  const result = await db
    .collection(`stores/${storeId}/roles`)
    .where('name', '==', roleName)
    .limit(2)
    .get();

  if (result.size !== 1) {
    throw new HttpsError(
      'failed-precondition',
      'The employee role must match exactly one store role document.'
    );
  }

  const doc = result.docs[0];
  const data = doc.data();
  const permissions = Array.isArray(data.permissions)
    ? [...new Set(data.permissions.filter((p) => typeof p === 'string'))]
    : [];

  return { id: doc.id, name: roleName, permissions };
}

exports.migrateEmployeeToFirebaseAuth = onCall(
  {
    region: 'asia-southeast1',
    enforceAppCheck: true,
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Sign in first.');
    }
    if (request.auth.token.email_verified !== true) {
      throw new HttpsError('permission-denied', 'Verify the manager email first.');
    }

    const storeId = checkedId(request.data?.storeId, 'storeId');
    const employeeId = checkedId(request.data?.employeeId, 'employeeId');
    await requireEmployeeManager(request.auth.uid, storeId);

    const employeeRef = db.doc(
      `stores/${storeId}/employees/${employeeId}`
    );
    const employeeSnap = await employeeRef.get();
    if (!employeeSnap.exists) {
      throw new HttpsError('not-found', 'Employee record not found.');
    }

    const employee = employeeSnap.data();
    const assignedStoreId = String(
      employee.assignedStoreId || employee.storeId || ''
    );
    if (assignedStoreId !== storeId) {
      throw new HttpsError(
        'permission-denied',
        'Employee is not assigned to this store.'
      );
    }

    const uid = uidFor(storeId, employeeId);
    const email = normalizedEmail(employee.email);
    if (!email) {
      throw new HttpsError(
        'failed-precondition',
        'Add and verify an employee email before migration.'
      );
    }
    if (employee.authUid && employee.authUid !== uid) {
      throw new HttpsError(
        'already-exists',
        'Employee is already mapped to another UID. Resolve it manually.'
      );
    }

    const migrationRef = db.doc(`employee_auth_migrations/${uid}`);
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(migrationRef);
      if (snap.exists) {
        const previous = snap.data();
        if (
          previous.storeId !== storeId ||
          previous.employeeId !== employeeId ||
          previous.email !== email
        ) {
          throw new HttpsError(
            'already-exists',
            'Migration journal conflict. Resolve it manually.'
          );
        }
      } else {
        tx.create(migrationRef, {
          storeId,
          employeeId,
          email,
          requestedBy: request.auth.uid,
          status: 'REQUESTED',
          createdAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
    });

    const journalSnap = await migrationRef.get();
    const journal = journalSnap.data();

    if (journal.status === 'MIGRATED') {
      if (journal.authUid !== uid || employee.authUid !== uid) {
        throw new HttpsError(
          'failed-precondition',
          'Migration journal and employee mapping disagree.'
        );
      }
      const memberSnap = await db.doc(`stores/${storeId}/members/${uid}`).get();
      if (!memberSnap.exists || memberSnap.data().employeeId !== employeeId) {
        throw new HttpsError(
          'failed-precondition',
          'Migrated membership is missing or inconsistent.'
        );
      }
      return { ok: true, status: 'MIGRATED', employeeId, uid };
    }

    const legacyPassword =
      typeof employee.password === 'string' ? employee.password : '';
    if (legacyPassword.length < 6 || legacyPassword.length > 4096) {
      throw new HttpsError(
        'failed-precondition',
        'Use the verified password-reset process for this employee.'
      );
    }
    if (legacyPassword === 'Cashier123!') {
      throw new HttpsError(
        'failed-precondition',
        'The shared default password must be reset individually first.'
      );
    }

    const roleName = String(employee.role || '').trim();
    if (!roleName) {
      throw new HttpsError(
        'failed-precondition',
        'Assign a valid store role before migration.'
      );
    }
    const role = await findRole(storeId, roleName);

    let authUser = await userByEmailOrUid(uid, email);
    if (authUser && journal.authUid !== uid) {
      throw new HttpsError(
        'already-exists',
        'An Auth account exists without a matching migration marker. Resolve it manually.'
      );
    }

    if (!authUser) {
      try {
        authUser = await auth.createUser({
          uid,
          email,
          password: legacyPassword,
          displayName: String(employee.fullName || 'Employee').slice(0, 128),
          emailVerified: false,
          disabled: employee.active === false,
        });
        await migrationRef.set(
          {
            authUid: uid,
            status: 'AUTH_CREATED',
            updatedAt: FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
      } catch (error) {
        if (
          error.code === 'auth/email-already-exists' ||
          error.code === 'auth/uid-already-exists'
        ) {
          const latestJournal = (await migrationRef.get()).data();
          authUser = await userByEmailOrUid(uid, email);
          if (!authUser || latestJournal.authUid !== uid) {
            throw new HttpsError(
              'already-exists',
              'Auth account conflict. Resolve it manually.'
            );
          }
        } else {
          logger.error('Employee Auth account creation failed.', {
            code: error.code || 'unknown',
          });
          throw new HttpsError(
            'failed-precondition',
            'Account creation did not finish. Retry or review the migration journal.'
          );
        }
      }
    }

    if (!authUser || normalizedEmail(authUser.email) !== email) {
      throw new HttpsError('already-exists', 'Auth account conflict.');
    }

    const memberRef = db.doc(`stores/${storeId}/members/${uid}`);
    const userIndexRef = db.doc(`user_memberships/${uid}`);

    await db.runTransaction(async (tx) => {
      const [freshEmployee, memberSnap, indexSnap, freshJournal] =
        await Promise.all([
          tx.get(employeeRef),
          tx.get(memberRef),
          tx.get(userIndexRef),
          tx.get(migrationRef),
        ]);

      if (!freshEmployee.exists) {
        throw new HttpsError('not-found', 'Employee record disappeared.');
      }
      const latestEmployee = freshEmployee.data();
      if (
        String(latestEmployee.assignedStoreId || latestEmployee.storeId || '') !==
          storeId ||
        normalizedEmail(latestEmployee.email) !== email ||
        (latestEmployee.authUid && latestEmployee.authUid !== uid)
      ) {
        throw new HttpsError(
          'failed-precondition',
          'Employee data changed during migration. Review before retrying.'
        );
      }
      if (!freshJournal.exists || freshJournal.data().authUid !== uid) {
        throw new HttpsError(
          'failed-precondition',
          'Migration UID marker is missing. Resolve it manually.'
        );
      }
      if (
        memberSnap.exists &&
        (memberSnap.data().employeeId !== employeeId ||
          memberSnap.data().storeId !== storeId)
      ) {
        throw new HttpsError(
          'already-exists',
          'A different employee already uses this membership UID.'
        );
      }

      const memberData = {
        uid,
        storeId,
        employeeId,
        roleId: role.id,
        role: role.name,
        permissions: role.permissions,
        active: latestEmployee.active !== false,
        updatedAt: FieldValue.serverTimestamp(),
      };
      tx.set(memberRef, {
        ...memberData,
        createdAt: memberSnap.exists
          ? memberSnap.data().createdAt || FieldValue.serverTimestamp()
          : FieldValue.serverTimestamp(),
      });

      const oldIndex = indexSnap.exists ? indexSnap.data() : {};
      const oldMemberships =
        oldIndex.memberships && typeof oldIndex.memberships === 'object'
          ? oldIndex.memberships
          : {};
      tx.set(userIndexRef, {
        uid,
        memberships: {
          ...oldMemberships,
          [storeId]: {
            storeId,
            employeeId,
            roleId: role.id,
            active: latestEmployee.active !== false,
          },
        },
        updatedAt: FieldValue.serverTimestamp(),
      });

      tx.update(employeeRef, {
        authUid: uid,
        authEmail: email,
        authMigrationStatus: 'MIGRATED',
        authMigratedAt: FieldValue.serverTimestamp(),
      });
      tx.set(
        migrationRef,
        {
          authUid: uid,
          status: 'MIGRATED',
          migratedBy: request.auth.uid,
          updatedAt: FieldValue.serverTimestamp(),
        },
        { merge: true }
      );
    });

    return { ok: true, status: 'MIGRATED', employeeId, uid };
  }
);
```

### Ano ang pinoprotektahan ng sample

- **Store authorization:** kumukuha ito ng manager identity mula sa Firebase Auth token at server-managed membership. Hindi ito tumatanggap ng `actorRole` o `managerUid` mula sa request body. Callable Functions ang nagdadala ng Auth context sa request.[1]
- **Email conflict:** kung ginagamit na ng ibang UID ang email, humihinto ang migration. Hindi nito binabago o inaangkin ang kasalukuyang account.
- **Retry:** pareho ang UID para sa parehong store at employee. Kapag matagumpay na naisulat ang migration journal, maaaring ulitin ang tawag nang hindi pinapalitan ang kasalukuyang Firebase password.
- **Partial failure:** hiwalay ang Firebase Auth creation at Firestore transaction, kaya hindi atomic ang dalawa. Itinatala ng journal ang progress. Kung may Auth user pero walang `authUid` marker dahil naputol ang function sa pagitan ng dalawang writes, humihinto ito para sa manual admin reconciliation sa halip na basta ikabit ang account.
- **Walang password echo:** hindi ibinabalik o nilolog ang legacy password. Sa unang migration, ginagamit lamang ito ng Admin SDK para itakda ang Auth password.
- **App Check:** nire-require ng callable ang valid App Check token; kailangan ding i-enable ang provider para sa Android release app.[7]

Huwag gamitin ang sample para mag-import ng `Cashier123!`. Para sa mga account na iyon, magsagawa muna ng indibidwal na password reset sa beripikadong email. Pagkatapos, idagdag ang secure na onboarding/reset path na lumilikha ng bagong Auth account nang hindi nagpapakita ng temporary password sa client. Ang Firebase Admin SDK ay maaaring gumawa ng password-reset action link; ihatid ito sa pamamagitan ng pinagkakatiwalaang email sender at huwag ibalik ang link sa app response.[8]

## Halimbawa ng makitid na Firestore rules

Ang snippet na ito ay gabay sa membership at employee access; hindi ito buong kapalit ng rules para sa lahat ng POS collections. Iangkop ang owner rules at permissions sa aktuwal na app queries.

```firestore
function signedIn() {
  return request.auth != null;
}

function memberPath(storeId) {
  return /databases/$(database)/documents/stores/$(storeId)/members/$(request.auth.uid);
}

function hasStorePermission(storeId, permission) {
  return signedIn() &&
    request.auth.token.email_verified == true &&
    exists(memberPath(storeId)) &&
    get(memberPath(storeId)).data.active == true &&
    get(memberPath(storeId)).data.permissions is list &&
    get(memberPath(storeId)).data.permissions.hasAny([permission, 'ALL']);
}

match /stores/{storeId}/members/{uid} {
  allow get: if signedIn() && request.auth.uid == uid;
  allow list: if hasStorePermission(storeId, 'EMPLOYEE_CASHIERS');
  allow create, update, delete: if false;
}

match /user_memberships/{uid} {
  allow get: if signedIn() && request.auth.uid == uid;
  allow list, create, update, delete: if false;
}

match /stores/{storeId}/employees/{employeeId} {
  allow read: if hasStorePermission(storeId, 'EMPLOYEE_CASHIERS');
  allow create, update, delete:
    if hasStorePermission(storeId, 'EMPLOYEE_CASHIERS');
}

match /employee_auth_migrations/{uid} {
  allow read, write: if false;
}
```

Bago ilagay ang mga rule na ito, alisin ang kasalukuyang broad wildcard para sa lahat ng store subcollections. Magdagdag ng hiwa-hiwalay na `match` at permission check sa bawat collection. Ang Admin SDK sa Cloud Function ay gumagamit ng trusted server privileges; kaya kailangang gawin ng function mismo ang authorization checks na hindi na ginagawa ng client rules.[3][5]

Ang snippet ay nagpapahintulot lang sa employee-manager permission na bumasa ng employee document. Kung kailangang mabasa ng ordinaryong cashier ang sarili niyang profile, gumawa ng hiwalay na safe profile document o membership data. Hindi kayang itago ng rules ang salary, address, o anumang sensitibong field sa loob ng parehong employee document.[4]

## Mga hakbang sa rollback at pagsusuri

Huwag i-delete ang Firebase Auth user kapag may app o rules problem. Iwan ang Auth user at migration journal, ayusin ang membership o app mapping, at muling patakbuhin ang idempotent function. Huwag ibalik ang migrated account sa plaintext fallback; panatilihin ang old path para lamang sa employees na wala pang `authUid`.

Panatilihin ang legacy password field nang maikli at kontrolado hanggang gumagana ang bagong app login at napalitan ang POS PIN/refund checks. Kung kailangan ng rollback bago ang cutover, ibalik ang dating app/rules para sa mga hindi pa migrated na account. Para sa migrated account, panatilihin ang Auth account at ayusin ang bagong client sa halip na gumawa ng pangalawang identity.

Bago burahin ang plaintext, subukan sa Firebase Emulator Suite at sa test store ang mga sumusunod: matagumpay na migrasyon; ulit na tawag; maling store; hindi manager na tumatawag; duplicate email na ibang UID; employee na walang email; password na mas maikli sa anim na character; shared default password; nawawalang role; employee na disabled; App Check na walang token; at outage sa pagitan ng Auth creation at Firestore linking. Tiyaking hindi nakakabasa ng employee documents ang cashier na walang `EMPLOYEE_CASHIERS` permission.

Ang custom claims ay maaari ring magdala ng role o store ID, pero server-only ang pagtatakda at pinapalitan ng `setCustomUserClaims()` ang kasalukuyang custom-claims object. Hindi ito ginagamit ng sample; membership documents ang source of truth para maiwasan ang hindi sinasadyang pagkawala ng ibang claims.[6]

## Mga opisyal na sanggunian

[1]: https://firebase.google.com/docs/functions/callable "Firebase callable functions"
[2]: https://firebase.google.com/docs/auth/admin/manage-users "Manage users in Firebase Authentication"
[3]: https://firebase.google.com/docs/firestore/security/rules-structure "Firestore Security Rules structure"
[4]: https://firebase.google.com/docs/firestore/security/rules-fields "Firestore Security Rules field-level security"
[5]: https://firebase.google.com/docs/firestore/security/rules-conditions "Firestore Security Rules conditions"
[6]: https://firebase.google.com/docs/auth/admin/custom-claims "Firebase Authentication custom claims"
[7]: https://firebase.google.com/docs/app-check/cloud-functions "Use App Check with Cloud Functions"
[8]: https://firebase.google.com/docs/auth/admin/email-action-links "Generate email action links with the Admin SDK"
[9]: https://firebase.google.com/docs/functions/get-started "Get started with Cloud Functions for Firebase"
