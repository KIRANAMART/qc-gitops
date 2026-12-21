# Email on dev: log mailer now, Brevo later (KAN-170)

The backend sends staff password reset emails (KAN-158) from the **worker** (queued notification).

## Now: log mailer (default, nothing to set up)
`MAIL_MAILER: log` in `envs/dev/qc-backend/values.yaml`. The whole email, with the reset link, is
printed in the worker log:
```bash
kubectl -n kiranamart-dev logs deploy/qc-backend-worker --since=10m | grep -o 'https://admin[^ "]*reset-password?token=[^ "<]*' | sed 's/=3D/=/g' | tail -1
```
The admin web dev e2e test (`pnpm test:e2e:dev` in qc-admin-web) reads the link the same way.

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
   For the e2e test with Brevo on, paste the link: `E2E_RESET_LINK='<link>' pnpm test:e2e:dev`.

Rotate the SMTP key in Brevo when someone leaves or every 90 days: create a new key, step 3, delete the old key.
