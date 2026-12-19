# Observability on dev (KAN-40)

Free tiers only (doc 15). The 12 GB dev node is too small for Prometheus + Loki + Tempo, so it runs
one small agent and sends everything out:

| What | Where | Free limit |
|---|---|---|
| Metrics + logs | Grafana Alloy (`apps/monitoring.yaml`, ns `monitoring`) -> Grafana Cloud | 10k series, 50 GB logs, 14 days |
| Errors | Sentry SDK in each app (`qc-backend` first) -> sentry.io | 5k errors/month |
| Alerts | Grafana Cloud alerting -> email per area (infra, payments, security) | included |

Traces (OpenTelemetry in the backend) and Sentry in the web apps are follow-ups.

## What Alloy collects
- `probe_success{job="integrations/blackbox/qc-backend-health"}` (and `...-ready`): 1 = up,
  0 = down. Probes `http://qc-backend-api.kiranamart-dev.svc:8000/health` and `/ready` every 60 s.
- `container_cpu_usage_seconds_total`, `container_memory_working_set_bytes` (cAdvisor) for
  namespaces kiranamart-dev, argocd, monitoring.
- Logs of every container in kiranamart-dev and argocd, labels `namespace pod container app component`,
  all with `cluster="kiranamart-dev"`.

## Secret `grafana-cloud` (namespace monitoring)
Grafana Cloud portal > your stack:
- Prometheus "Details": remote write URL (`.../api/prom/push`) + username (number).
- Loki "Details": URL + `/loki/api/v1/push` + username (number).
- Security > Access policies: policy `kiranamart-dev-alloy`, scopes `metrics:write`, `logs:write`,
  create a token.

```bash
kubectl create secret generic grafana-cloud -n monitoring --dry-run=client -o yaml \
  --from-literal=GRAFANA_CLOUD_PROM_URL='https://prometheus-prod-XX.grafana.net/api/prom/push' \
  --from-literal=GRAFANA_CLOUD_PROM_USER='123456' \
  --from-literal=GRAFANA_CLOUD_LOKI_URL='https://logs-prod-XXX.grafana.net/loki/api/v1/push' \
  --from-literal=GRAFANA_CLOUD_LOKI_USER='654321' \
  --from-literal=GRAFANA_CLOUD_TOKEN='glc_...' \
  | kubeseal -o yaml > platform/dev/sealed/grafana-cloud.sealed.yaml
```
After a token change: reseal, push, then `kubectl -n monitoring rollout restart deploy/alloy`.

## Sentry DSN (backend)
Sentry project `qc-backend` (platform Laravel) > Settings > Client Keys > DSN. Add it to the sealed
`qc-backend-env` without touching the other keys:
```bash
kubectl create secret generic qc-backend-env -n kiranamart-dev --dry-run=client -o yaml \
  --from-literal=SENTRY_LARAVEL_DSN='https://...@o....ingest.sentry.io/...' \
  | kubeseal -o yaml --merge-into platform/dev/sealed/qc-backend-env.sealed.yaml
```
`SENTRY_ENVIRONMENT` comes from `charts/qc-backend/values.yaml` (= env name).

## Alerts (set up in Grafana Cloud > Alerting, not in Git)
1. Contact points (type Email): `infra-email`, `payments-email`, `security-email`, each with its own address.
2. Notification policies: default policy -> `infra-email`; child policy `area = payments` ->
   `payments-email`; child policy `area = security` -> `security-email`.
3. Alert rule `Backend down`: query `min(probe_success{job=~"integrations/blackbox/qc-backend-.*"})`, threshold below 1,
   pending period 3m, label `area = infra`.
Every new rule gets an `area` label; without it, it goes to infra.

## Checks
- Metrics: Explore > Prometheus: `probe_success{job=~"integrations/blackbox/qc-backend-.*"}` shows 1.
- Logs: `kubectl -n kiranamart-dev run kan40-log --image=busybox:1.37 --restart=Never -- sh -c 'echo KAN-40 log test; sleep 120'`,
  then Explore > Loki: `{namespace="kiranamart-dev"} |= "KAN-40 log test"`. Delete the pod after.
- Alert: Contact points > `infra-email` > Test.
- Sentry: `kubectl -n kiranamart-dev exec deploy/qc-backend-api -- php artisan sentry:test`.
- Agent health: `kubectl -n monitoring logs deploy/alloy -c alloy | grep -i error`.
