# Kong API gateway (dev) — KAN-39

All backend traffic enters through **Kong OSS 3.9** (Apache-2.0, free) in **DB-less** mode.
Config lives only in Git: `platform/dev/kong/` (Argo CD app `platform-dev` syncs it). No Admin API.

```
Internet -> Traefik (HTTPS, Let's Encrypt) -> Kong (routes, rate limit, X-Request-Id) -> qc-backend-api:8000
```

| Route | Path | Notes |
|---|---|---|
| admin-v1 / customer-v1 / vendor-v1 | `/admin/v1`, `/customer/v1`, `/vendor/v1` | to the backend, path kept |
| backend-other | `/` | `/health`, `/ready`, `/horizon` |
| rate-limit-test | `/gateway/rate-limit-test` | answered by Kong, **5 per minute**, for the 429 check |

Plugins: `correlation-id` (global, `X-Request-Id`, uuid, echoed on every response; Laravel keeps the
same id), `rate-limiting` (backend: 600 per minute per client IP, `local` policy; finer limits stay in
Laravel, KAN-72). Partner API (`/partner/v1`, own endpoint) comes in Release 2.

## Change the config
1. Edit `platform/dev/kong/kong-config.yaml`.
2. Bump `kiranamart.dev/config-version` in `platform/dev/kong/kong.yaml` (DB-less Kong reads the
   file only at start, so the bump restarts the pod).
3. PR, merge; Argo CD syncs. Rollback = `git revert`.

## Check
```bash
curl -si https://api.<domain>/admin/v1/health | grep -iE '^HTTP|x-request-id'
for i in $(seq 1 7); do curl -s -o /dev/null -w '%{http_code}\n' https://api.<domain>/gateway/rate-limit-test; done   # 200 x5, then 429
kubectl -n kiranamart-dev logs deploy/kong --tail=20
```
Resources: one pod, 1 nginx worker, 128Mi request / 384Mi limit (small ARM node).
