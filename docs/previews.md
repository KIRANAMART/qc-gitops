# PR preview environments (KAN-30)

Every pull request from a `KAN-*` branch in a web app repo gets its own temporary URL.
First qc-admin-web; customer/vendor web follow the same pattern.

| Step | What happens |
|---|---|
| PR opened / new commit | App repo `preview.yml`: shared `container-image.yml` builds the PR head commit, scans it, pushes `ghcr.io/kiranamart/<app>:<head SHA>` (arm64) and signs it; then one sticky PR comment with the URL. |
| Within ~3 min | `apps/previews.yaml` (ApplicationSet, pull request generator, polls GitHub every 180 s) creates Application `<app>-pr-<N>`: namespace `kiranamart-preview-<short>-pr-<N>`, host `https://<short>-pr-<N>.<domain>`, `image.tag` = head SHA. |
| PR closed or merged | The PR leaves the generator, the Application is deleted (resources finalizer), and with it the Namespace (the preview chart owns it: `ownNamespace.enabled`). |

Small node rules: 1 pod per preview, 384Mi limit, namespace quota 1Gi. Previews use the dev backend.

## One-time: sealed secret for previews

Each preview has its own namespace, so the normal namespace-scoped `qc-admin-web-env` can't be used.
Seal the same values once with `--scope cluster-wide` and paste the result into
`previews/qc-admin-web/values.yaml` under `sealedEnv.encryptedData`:

```bash
kubectl get secret qc-admin-web-env -n kiranamart-dev -o json \
  | jq '{apiVersion, kind, type, data, metadata: {name: .metadata.name}}' \
  | kubeseal --scope cluster-wide -o yaml \
  | yq '{"sealedEnv": {"encryptedData": .spec.encryptedData}}'
```

## Check

```bash
kubectl get applications -n argocd -l kiranamart.io/env=preview
kubectl get ns -l kiranamart.io/preview=true
```

## Add another web app

1. `apps/previews.yaml`: add a list element (`app`, `short`, `domain`).
2. `previews/<app>/values.yaml` (copy the admin one, drop `sealedEnv` if the app has no secrets).
3. Copy `.github/workflows/preview.yml` into the app repo and change the host prefix.
