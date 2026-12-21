# Google sign-in for customers (KAN-174 IAM-I5, sub-tasks KAN-247/248)

"Continue with Google" on the customer web uses **Google Identity Services**: Google's own button opens
Google's account picker, Google gives the browser an **ID token**, the customer web sends it to the backend,
and the backend checks it (Google's signature, our client id, expiry) before signing the customer in.
Only a **client id** is needed. It is public (it is visible in the page), so it lives in plain values here.
No client secret is used or stored.

## 1. Create the OAuth client (Anish, Google account, ~10 minutes)
1. https://console.cloud.google.com -> create project **kiranamart-dev** (or pick the existing one).
2. Menu **Google Auth Platform** -> **Get started** (first time):
   - App name `KiranaMart (dev)`, support email = your Gmail.
   - Audience **External**. Contact email = your Gmail. Accept the policy -> Create.
3. **Audience**: leave publishing status **Testing**. Under **Test users** add the Gmail accounts that may sign in
   on dev (yours + testers, max 100). Others see "access blocked" while the app is in Testing: that is fine for dev.
4. **Data access**: no extra scopes needed (Sign in with Google only uses `openid email profile`).
5. **Clients** -> **Create client**:
   - Application type **Web application**, name `customer-web-dev`.
   - **Authorized JavaScript origins**:
     - `https://shop.130-210-93-66.sslip.io` (dev customer web)
     - `http://localhost` and `http://localhost:3000` (local `pnpm dev`; Google needs both for localhost)
   - **Authorized redirect URIs**: leave empty (popup flow, no redirect).
   - Create -> copy the **Client ID** (`<number>-<random>.apps.googleusercontent.com`). Ignore the client secret.
   New origins can take a few minutes (up to a few hours) to work.

If Google refuses the sslip.io origin, sign-in on dev waits for the brand domain (accounts/03-brand-domain.md);
local testing with `http://localhost:3000` still works.

## 2. Put the client id in dev (PR in this repo)
Same value in both files:
```yaml
# envs/dev/qc-customer-web/values.yaml
env:
  GOOGLE_CLIENT_ID: "1234567890-abc.apps.googleusercontent.com"
# envs/dev/qc-backend/values.yaml
env:
  CUSTOMER_GOOGLE_CLIENT_IDS: "1234567890-abc.apps.googleusercontent.com"
```
`scripts/validate.sh`, PR `KAN-247: Google OAuth client id for dev`, merge. Argo CD restarts both apps.
Later the Android/iOS app clients are added to `CUSTOMER_GOOGLE_CLIENT_IDS` comma separated.

## 3. Check (AC "Google sign-in works on dev")
1. Open https://shop.130-210-93-66.sslip.io -> Login -> **Continue with Google** -> pick a test user.
2. New Google account: "Add your mobile number to finish signing in with Google" -> mobile -> OTP from the log:
   `kubectl -n kiranamart-dev logs deploy/qc-backend-api --since=5m | grep 'SMS (log driver)' | tail -1`
   -> signed in, complete profile shows your Google name and email.
3. Log out, Continue with Google again -> signed straight in (same account: Account page shows the same mobile).
4. Log out, log in with the same mobile by OTP -> same account (Google linked).

Errors: backend `503 GOOGLE_SIGN_IN_UNAVAILABLE` = `CUSTOMER_GOOGLE_CLIENT_IDS` empty or Google keys unreachable;
`401 GOOGLE_TOKEN_INVALID` = client ids differ between the two apps, or the token expired.
Browser console "origin not allowed" = step 1.5 origin missing or not active yet.

## Production later
Own project `kiranamart-prod`, publishing status **In production** (Google brand verification: logo, privacy
policy and terms URLs on the real domain), origin = the real shop domain.
