# qc-gitops

GitOps repo for Argo CD: Helm values per environment (dev, staging, prod) and gateway (Kong) config. What is in this repo is what runs in the cluster.

## Status
KAN-38 (OPS-1) added the layout: Argo CD bootstrap (v3.6.6, GitHub login via Dex, no admin user), app of apps, ApplicationSet "services" (matrix of `envs/*/env.yaml` x `envs/<env>/*/`), library chart `kiranamart-lib` + one chart per service, dev values. KAN-35 added cluster add-ons in `apps/platform.yaml` (cert-manager v1.21.4 with Let's Encrypt ClusterIssuers, Sealed Secrets chart 2.22.0, app `platform-dev` = `platform/dev`: namespace limits, sample whoami app, `sealed/` for SealedSecrets). Dev domain until a real one: `<node-ip-dashed>.sslip.io`. Cluster setup steps: docs/setup.md, secrets: docs/secrets.md. KAN-36 added dev data services in `platform/dev/data/` (PostgreSQL 17 + PostGIS, Redis, nightly backup to OCI Object Storage + weekly restore check): docs/data-services.md. KAN-47 deploys qc-backend to dev: api (HTTPS ingress via cert-manager), Horizon worker, scheduler, PreSync migrations; DB/Redis passwords via `secretEnv` (secretKeyRef to the KAN-36 secrets), own keys in sealed `qc-backend-env` (APP_KEY). Images are multi-arch (node is ARM). KAN-30 PR previews: `apps/previews.yaml` (pull request generator, KAN-* branches of qc-admin-web) -> `kiranamart-preview-admin-pr-<N>`, `https://admin-pr-<N>.<domain>`, values `previews/<app>/values.yaml`; the chart owns the Namespace so PR close deletes it (docs/previews.md). KAN-268: Google Maps keys for qc-admin-web (browser key plain, server key sealed): docs/google-maps.md. KAN-270: the same for qc-customer-web plus Places API (New), own server key in sealed `qc-customer-web-env`. KAN-325: the same for qc-vendor-web (`qc-vendor-web-env`, Places API (New) only). KAN-381: product photos in the private bucket, shop sizes through the Cloudflare image CDN of qc-infra-terraform (`CATALOG_MEDIA_URL`): docs/product-photos.md. Links in emails about files: `CATALOG_FILES_URL` (KAN-382), `PRICING_FILES_URL` (KAN-449). Staging/prod envs and Argo Rollouts canary come later.

## Commands
| Task | Command |
|---|---|
| **Tests / validate** | `scripts/validate.sh` (helm lint --strict, helm template + kubeconform, kustomize build of bootstrap/argocd) |
| Render one service | `helm dependency build charts/qc-admin-web && helm template qc-admin-web charts/qc-admin-web -f envs/dev/qc-admin-web/values.yaml --set global.domain=dev.kiranamart.example` |
| Seal a secret | `kubectl create secret generic X -n NS --from-literal=K=V --dry-run=client -o yaml \| kubeseal -o yaml > platform/dev/sealed/X.sealed.yaml` (docs/secrets.md) |
| Render Argo CD install | `kubectl kustomize bootstrap/argocd` |

CI (`pr-checks.yml`): governance, security, "GitOps (helm lint, kubeconform)".

## Structure
- Add a service: `charts/<service>/` (depends on `kiranamart-lib`, `templates/all.yaml` includes it) + `envs/<env>/<service>/values.yaml`. Add an environment: `envs/<env>/env.yaml`.
- Deploy: dev is automatic (KAN-29): after a merge to main in an app repo, qc-ci-templates `promote-dev.yml` pushes `deploy(dev): <svc> <sha7>` changing `envs/dev/<svc>/values.yaml` `image.tag` (full commit SHA) via a deploy key (ruleset bypass). Staging/prod = PR that changes `image.tag`. Secrets: `envFromSecret` names a Secret that comes from a SealedSecret in `platform/dev/sealed/` (KAN-35); a plain Secret is never in Git (`validate.sh` fails on one).

## Rules
- dev deploys automatically after merge; staging by PR promotion; prod needs approval and uses canary (Argo Rollouts).
- **Rollback = `git revert`** of the change here. Never `kubectl edit` in a cluster.
- Image tags are immutable (commit SHA), never `latest`.
- No plain secrets here: only SealedSecrets (Phase 1). External Secrets Operator + a cloud secret store come with AWS (Build Phase 3).

## How we work (all KiranaMart repos)
- Every change starts from a Jira ticket in project **KAN** (kiranamartshop.atlassian.net).
- Branch: `KAN-123-short-name` from `main`. Commits and PR title start with `KAN-123: `.
- Never push to `main`. Open a PR and fill the template: paste the Jira acceptance criteria the bot posts, tick only what is really done, tick the Definition of Done.
- PR checks that must be green: Jira key in branch/title, Jira acceptance criteria ticked, Definition of Done ticked, secret scan (gitleaks), plus this repo's own quality job.
- Rules: [CONTRIBUTING.md](CONTRIBUTING.md) and the [working agreement](https://github.com/KIRANAMART/qc-ci-templates/blob/main/WORKING_AGREEMENT.md).

## Design docs (source of truth for requirements)
| Doc | Link |
|---|---|
| 01 BRD | https://claude.ai/artifact/JTCgwKczSLmZze9zcMJ43w |
| 02 Questionnaire and decision register | https://claude.ai/artifact/R8cbQzzZYrVgCoAWe9CrpC |
| 03 SRS | https://claude.ai/artifact/6rgPpw854w5VnDjYR7HTc4 |
| 04 Solution architecture HLD/LLD | https://claude.ai/artifact/1MQMzWm4Z4xTzq8EPTjha4 |
| 05 App architecture web and mobile | https://claude.ai/artifact/HMGKFegPAH3rUNrb1WpBnM |
| 06 DB design and ERD | https://claude.ai/artifact/79VxMBMY1ZtptHvjjP1XgG |
| 07 API and integration contracts | https://claude.ai/artifact/SrZXjdhHknnDG26tfYYETu |
| 08 Business workflows and state machines | https://claude.ai/artifact/NW66Hq5jYQi6ZNrWCbZSsp |
| 09 Security and privacy | https://claude.ai/artifact/9VoP5hiviHzfj2SzLc8iim |
| 10 DevOps and deployment | https://claude.ai/artifact/Hf4o6Vg9S92mU7pN2972Nd |
| 11 Roadmap and milestones | https://claude.ai/artifact/PvrnXChC1ZoqnMXayCXooi |
| 12 Claude Code skills and plugins | https://claude.ai/artifact/Jgd5AU6LWepc7fUMK91z93 |
| 13 Admin web modules and theme | https://claude.ai/artifact/7Y8944sJj8UgRVEte1MGqF |
| 14 Sprint 0 kickoff plan | https://claude.ai/artifact/Bq1ZFCtqpp8H64za8uCxFi |

## Never do
- **This repo is public.** Never commit secrets, API keys, tokens, passwords, `.env` files or customer data. Secrets live in AWS Secrets Manager; local values go in `.env` (git-ignored).
- Never push to `main`, force-push shared branches, or merge without green checks and a review.
- Never edit generated code by hand (generated API clients, lockfiles except through the package manager).
- Never disable, skip or delete a test or check to make CI pass. Fix the cause.
- Never add a dependency without saying why in the PR.
