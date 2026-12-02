# FIELD GUARD — secure worker activation API

This Cloudflare Worker registers each worker's National ID securely and lets the worker set a password once. National IDs are never stored in plaintext; only SHA-256 hashes are used as Firestore document IDs.

## Deploy
1. Create a Cloudflare Worker named `field-guard-password-admin`.
2. Paste `index.js` into its editor and deploy.
3. Set variables:
   - `FIREBASE_PROJECT_ID` = `field-guard-4cbb8`
   - `FIREBASE_API_KEY` = the Firebase Web API key
   - `ALLOWED_ORIGIN` = `https://yoursmartsite-com.github.io`
4. Set secrets:
   - `SERVICE_ACCOUNT_EMAIL`
   - `SERVICE_ACCOUNT_PRIVATE_KEY` (newly rotated PEM key; never commit it)
5. Grant the service account only the Firestore document access and Firebase Authentication user-update permissions required.
6. Configure the deployed Worker URL as `window.FIELD_GUARD_API_URL` before the Firebase scripts in `field-guard/index.html`, e.g. `window.FIELD_GUARD_API_URL='https://YOUR-WORKER.YOUR-SUBDOMAIN.workers.dev';`.
   - In `field-guard/mobile/lib/main.dart`, set `fieldGuardApiUrl` to the same deployed Worker URL before building the Android APK.
7. Configure a Cloudflare rate-limiting rule on this Worker endpoint (especially `activateWorker`) to slow National-ID guessing. Do not expose service-account credentials in the site.

## Flow
- Supervisor creates an employee with name, National ID, and generated 4-digit worker code.
- The authenticated supervisor calls `registerWorker`; the Worker checks the supervisor role and scope, then stores only a SHA-256 National-ID hash mapped to the employee UID.
- Worker enters the National ID and chooses/confirms a password. `activateWorker` checks the one-time activation record, updates the existing Firebase Auth account password, and marks the record activated.
- Later logins continue to use worker code + password.

## Firestore
Create no client-readable activation data. Add this rule before the final deny rule:
```
match /worker_activation/{activationId} {
  allow read, write: if false;
}
```
The Admin SDK REST API used by this Worker bypasses Firestore client rules.
