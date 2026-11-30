# FIELD GUARD — Secure worker password reset API

This Worker changes a worker's Firebase Authentication password using the Firebase Admin service account. The service-account private key is **never** placed in the website, this repository, or browser JavaScript.

## Cloudflare Worker setup

1. Rotate/revoke any service-account key that was previously pasted into a chat or uploaded. Do not reuse that key.
2. In Cloudflare Dashboard, create a Worker named `field-guard-password-admin`.
3. Paste the contents of `field-guard/worker/index.js` into the Worker editor and deploy it.
4. Add these Worker environment variables:
   - `FIREBASE_PROJECT_ID` = `field-guard-4cbb8`
   - `FIREBASE_API_KEY` = the Firebase web API key from the existing app configuration (not a service-account key)
   - `ALLOWED_ORIGIN` = `https://yoursmartsite-com.github.io`
5. Add these as **Secrets**, not plain variables:
   - `SERVICE_ACCOUNT_EMAIL` = service-account email
   - `SERVICE_ACCOUNT_PRIVATE_KEY` = a newly created, rotated private key in PEM format
6. Give that service account the minimum Google Cloud IAM permissions needed to read the Firestore admin/employee documents and update Firebase Authentication users. Do not grant project Owner.
7. Copy the deployed Worker URL. The dashboard frontend must be configured with that exact URL before the password-reset control can be enabled.

## API contract

- Method: `POST`
- Header: `Authorization: Bearer <Firebase ID token>`
- JSON body: `{"uid":"<worker Firebase UID>","newPassword":"<new password>" }`
- The caller must have an active `admins/{uid}` Firestore document and role `owner`, `admin`, or `manager`.
- A manager may reset passwords only for employees whose `managerUid` matches the manager's UID.
- Password length: 6–128 characters.

The Worker validates the caller's Firebase ID token with Identity Toolkit, checks the caller's role and worker scope in Firestore, then updates the target user's password through the authenticated Identity Toolkit Admin endpoint.

## Important

The API is not live until deployed in Cloudflare and supplied with the required secrets. Never paste a service-account key into GitHub, the website, or a ChatGPT message. A key exposed previously must be revoked before creating a replacement.
