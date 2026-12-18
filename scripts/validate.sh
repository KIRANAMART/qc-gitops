#!/usr/bin/env bash
# Offline checks for qc-gitops (used by CI and locally):
#   1. every envs/<env>/<service> has a chart, every chart passes helm lint --strict
#   2. helm template of every service x env validates against Kubernetes schemas (kubeconform)
#   3. Argo CD bootstrap (kustomize) and apps/ validate, Argo CD CRDs included
# Needs: helm (v3.8+/v4), kubeconform, and kustomize or kubectl.
set -euo pipefail
cd "$(dirname "$0")/.."

CRD_SCHEMAS='https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
KUBECONFORM=(kubeconform -strict -summary -schema-location default -schema-location "$CRD_SCHEMAS")
if command -v kustomize >/dev/null; then KUSTOMIZE=(kustomize build); else KUSTOMIZE=(kubectl kustomize); fi

fail=0
echo "== helm dependency build + lint + template =="
for chart in charts/*/; do
  name=$(basename "$chart")
  grep -q '^type: library' "$chart/Chart.yaml" && continue
  helm dependency build "$chart" >/dev/null
done

for envfile in envs/*/env.yaml; do
  envdir=$(dirname "$envfile")
  env=$(basename "$envdir")
  domain=$(sed -n 's/^domain: *//p' "$envfile")
  for svc in "$envdir"/*/; do
    name=$(basename "$svc")
    chart="charts/$name"
    if [[ ! -f "$chart/Chart.yaml" ]]; then
      echo "FAIL $envdir/$name has no chart $chart"; fail=1; continue
    fi
    args=(-f "$svc/values.yaml" --set "global.env=$env" --set "global.domain=$domain")
    echo "-- $name ($env)"
    helm lint --strict "$chart" "${args[@]}" >/dev/null || { echo "FAIL helm lint $name ($env)"; fail=1; }
    helm template "$name" "$chart" --namespace "kiranamart-$env" "${args[@]}" | "${KUBECONFORM[@]}" - || fail=1
    if helm template "$name" "$chart" "${args[@]}" | grep -E '^\s+image: .*:latest$'; then
      echo "FAIL $name ($env) uses :latest"; fail=1
    fi
  done
done

echo "== Argo CD bootstrap + apps =="
# Upstream Argo CD CRDs have no published JSON schema; everything else is validated.
"${KUSTOMIZE[@]}" bootstrap/argocd | "${KUBECONFORM[@]}" -skip CustomResourceDefinition - || fail=1
"${KUBECONFORM[@]}" bootstrap/root-app.yaml apps/ || fail=1

echo "== platform (cluster add-on config, KAN-35) =="
"${KUBECONFORM[@]}" platform/ || fail=1
if grep -rlE '^kind: *Secret *$' platform/ envs/ apps/ bootstrap/; then
  echo "FAIL plain Secret in Git; commit a SealedSecret instead (docs/secrets.md)"; fail=1
fi

[[ $fail -eq 0 ]] && echo "OK: all checks passed" || { echo "Validation failed"; exit 1; }
