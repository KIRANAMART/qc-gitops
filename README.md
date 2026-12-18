# qc-gitops

Argo CD GitOps for KiranaMart: what is in this repo is what runs in the cluster. Rollback = `git revert`.

Part of the **KiranaMart** quick commerce platform. Work is tracked in Jira project **KAN**.

## Layout (KAN-38)
```
bootstrap/argocd/      Argo CD install (pinned version) + GitHub login (Dex), RBAC, ingress
bootstrap/root-app.yaml  app of apps, applied once by hand
apps/                  what the root app creates: AppProject, Argo CD itself, ApplicationSet "services"
charts/kiranamart-lib/ shared Helm templates (Deployment, Service, Ingress, security defaults)
charts/<service>/      one Helm chart per service (qc-backend, qc-admin-web, qc-customer-web, qc-vendor-web)
envs/<env>/env.yaml    environment settings (namespace, cluster, domain)
envs/<env>/<service>/values.yaml  per-environment values; image.tag = commit SHA
platform/dev/          cluster add-on config (KAN-35): Let's Encrypt issuers, limits, sample app, sealed/ secrets
scripts/validate.sh    helm lint + kubeconform + kustomize (CI runs the same)
```
Flow: image pipeline pushes `ghcr.io/kiranamart/<repo>:<sha>` -> PR here changes `image.tag` -> merge -> Argo CD syncs (auto in dev).

Setup on the cluster: [docs/setup.md](docs/setup.md).

## How we work
- Branch from a Jira ticket: `KAN-123-short-name`
- PR title: `KAN-123: Short title`
- Every PR must pass the automatic checks: Jira link, Jira acceptance criteria ticked, Definition of Done ticked, secret scan, GitOps validation.

Read [CONTRIBUTING.md](CONTRIBUTING.md) before your first PR, and the [working agreement](https://github.com/KIRANAMART/qc-ci-templates/blob/main/WORKING_AGREEMENT.md).

> This repository is **public**. Never commit secrets, keys, passwords or customer data.
