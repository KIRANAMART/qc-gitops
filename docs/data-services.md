# Dev data services (KAN-36)

Everything runs on the k3s dev node in namespace `kiranamart-dev`, managed by Argo CD app `platform-dev`
(`platform/dev/data/`). Nothing here costs money: disk = node boot volume, backups = OCI Always Free Object Storage.

| Service | In-cluster address | Used for | Files |
|---|---|---|---|
| PostgreSQL 17 + PostGIS 3.6 | `postgres:5432`, db `qc_backend`, user `qc_app` | all modules | `postgres.yaml` |
| Redis 8 | `redis:6379` (password) | cache, cart, Horizon queues (no SQS in Phase 1) | `redis.yaml` |
| Nightly backup | CronJob `postgres-backup` 03:00 IST | pg_dump -> bucket `kiranamart-dev-backups/postgres/`, 14 days | `backup.yaml` |
| Restore test | CronJob `postgres-restore-check` Sunday 04:00 IST | restores newest dump into `restore_check`, then drops it | `backup.yaml` |
| Media bucket | `kiranamart-dev-media` (private) | KYC files of vendors ([kyc-files.md](kyc-files.md)), later images; apps use signed S3 URLs, CDN when a domain exists | qc-infra-terraform |

Only pods in `kiranamart-dev` can reach PostgreSQL/Redis (`network-policy.yaml`); nothing is exposed outside the cluster.
Data volumes (`data-postgres-0`, `data-redis-0`) are kept even if a StatefulSet is deleted.

## Secrets (SealedSecrets in `platform/dev/sealed/`)

| Secret | Keys |
|---|---|
| `postgres-credentials` | `POSTGRES_PASSWORD` (superuser, backups only), `APP_DB_PASSWORD` (role `qc_app`) |
| `redis-credentials` | `REDIS_PASSWORD` |
| `object-storage-s3` | `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` (OCI Customer Secret Key), `S3_ENDPOINT`. Used by the backup jobs and by qc-backend as `MEDIA_*` (KAN-322) |

```bash
kubectl create secret generic postgres-credentials -n kiranamart-dev \
  --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 24)" \
  --from-literal=APP_DB_PASSWORD="$(openssl rand -hex 24)" \
  --dry-run=client -o yaml | kubeseal -o yaml > platform/dev/sealed/postgres-credentials.sealed.yaml
```

Init scripts run only when the data folder is empty. To change a password later: update the SealedSecret, then
`kubectl -n kiranamart-dev exec postgres-0 -- psql -U postgres -c "ALTER ROLE qc_app PASSWORD '...'"`.

## Everyday commands

```bash
NS=kiranamart-dev
kubectl -n $NS exec -it postgres-0 -- psql -U qc_app -d qc_backend           # SQL shell
kubectl -n $NS exec -it redis-0 -- redis-cli info keyspace                     # Redis
kubectl -n $NS create job --from=cronjob/postgres-backup backup-$(date +%s)    # backup now
kubectl -n $NS create job --from=cronjob/postgres-restore-check restore-$(date +%s)  # restore test now
kubectl -n $NS logs job/<job-name> --all-containers
```

## Restore for real (data loss)

1. Scale writers down: `kubectl -n $NS scale deploy -l app.kubernetes.io/part-of=qc-backend --replicas=0`.
2. Download a dump (rclone, or OCI console) and copy it into the pod: `kubectl cp x.dump $NS/postgres-0:/tmp/x.dump`.
3. `kubectl -n $NS exec postgres-0 -- pg_restore -U postgres --clean --if-exists --no-owner --role=qc_app -d qc_backend /tmp/x.dump`
4. Scale writers back up (or let Argo CD self-heal do it).

## Image note

`postgis/postgis` has no arm64 build (the node is Ampere A1), so we use `imresamu/postgis`, the multi-arch build
by a postgis/docker-postgis maintainer. Same entrypoint and init scripts.
