# Email on dev: log mailer now, Brevo later (KAN-170)

The backend sends staff password reset emails (KAN-158) and staff invite emails (KAN-159, link to
`https://admin.<domain>/set-password`, KAN-171) from the **worker** (queued notifications). Vendor users with
an email get their invite and reset links by email too (KAN-175, links to `https://vendor.<domain>/...`); the SMS
copy of the same link is in the **API** log (`SMS (log driver)`).

## Now: log mailer (default, nothing to set up)
`MAIL_MAILER: log` in `envs/dev/qc-backend/values.yaml`. The whole email, with the reset link, is
printed in the worker log:
```bash
kubectl -n kiranamart-dev logs deploy/qc-backend-worker --since=10m | grep -o 'https://admin[^ "]*reset-password?token=[^ "<]*' | sed 's/=3D/=/g' | tail -1
```
Invite link of a new staff user: same command with `set-password` instead of `reset-password`.
The admin web dev e2e test (`pnpm test:e2e:dev` in qc-admin-web) reads both links the same way.

## Later: Brevo (free plan, 300 emails/day, SMTP relay)
Backend mailer `brevo` = Laravel's own SMTP transport to `smtp-relay.brevo.com:587` (no extra package).

1. Create a Brevo account (free). **Senders, Domains & Dedicated IPs > Senders**: add and verify the
   address emails come from. Once the brand domain exists, verify the domain (DKIM/DMARC records in
   Cloudflare) and use `no-reply@<domain>`; a gmail.com sender often lands in spam.
2. **SMTP & API > SMTP**: note the SMTP login (`xxxx@smtp-brevo.com`) and create an SMTP key.
3. Add the three values to the sealed `qc-backend-env` (other keys stay as they are):
   ```bash
   cd /var/www/html/kiranamart/qc-gitops
   read -rp 'SMTP login: ' L; read -rsp 'SMTP key: ' K; echo; read -rp 'From address: ' F
   kubectl create secret generic qc-backend-env -n kiranamart-dev --dry-run=client -o yaml \
     --from-literal=BREVO_SMTP_LOGIN="$L" --from-literal=BREVO_SMTP_KEY="$K" --from-literal=MAIL_FROM_ADDRESS="$F" \
     | kubeseal -o yaml --merge-into platform/dev/sealed/qc-backend-env.sealed.yaml
   unset L K F
   ```
4. In `envs/dev/qc-backend/values.yaml` set `MAIL_MAILER: brevo`. One PR with both files, merge,
   Argo CD syncs; then `kubectl -n kiranamart-dev rollout restart deploy/qc-backend-worker deploy/qc-backend-api`
   (env from a Secret is read only at pod start).
5. Check: admin web > Forgot password with a real staff email; the email arrives, the link opens
   `https://admin.<domain>/reset-password?token=...`. Brevo > **Transactional > Logs** shows it.
   Invite: admin web > Staff users > Add with your own email (plus address, e.g. `you+staff1@gmail.com`);
   the invite arrives with a link to `/set-password`.
   The e2e test invites made-up `@kiranamart.test` addresses, so with Brevo on keep running it
   against a local backend (log mailer), or set `MAIL_MAILER: log` back for the run.

Rotate the SMTP key in Brevo when someone leaves or every 90 days: create a new key, step 3, delete the old key.
