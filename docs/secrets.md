# Secrets in Git: Sealed Secrets (KAN-35)

This repo is public. A secret is committed **only** as a `SealedSecret`: encrypted with the cluster's public key,
only the Sealed Secrets controller in the cluster can decrypt it. `scripts/validate.sh` fails on any plain `kind: Secret`.

## Install kubeseal (laptop, once). Same version as the controller (apps/platform.yaml)
```bash
curl -sSL https://github.com/bitnami-labs/sealed-secrets/releases/download/v0.41.2/kubeseal-0.41.2-linux-amd64.tar.gz \
  | tar xz kubeseal && sudo install -m 755 kubeseal /usr/local/bin/ && rm kubeseal
kubeseal --version
```

## Seal a secret (needs the SSH tunnel + KUBECONFIG from qc-infra-terraform docs/k3s.md)
```bash
cd /var/www/html/kiranamart/qc-gitops
read -rsp 'value: ' V; echo
kubectl create secret generic qc-admin-web-env -n kiranamart-dev \
  --from-literal=AUTH_SESSION_SECRET="$V" --dry-run=client -o yaml \
  | kubeseal -o yaml > platform/dev/sealed/qc-admin-web-env.sealed.yaml
unset V
```
`read -s` keeps the value out of your shell history. Commit the `.sealed.yaml` in a PR; Argo CD (app `platform-dev`)
creates the real Secret in the cluster. To change one key later: same command, overwrite the file.

## Back up the sealing key (once, keep it offline)
If the node is rebuilt, a new controller cannot read old SealedSecrets unless you restore its key.
```bash
kubectl -n kube-system get secret -l sealedsecrets.bitnami.com/sealed-secrets-key -o yaml > ~/kiranamart-sealing-key.yaml
chmod 600 ~/kiranamart-sealing-key.yaml   # password manager / encrypted drive; never Git, never chat
```
Restore on a new cluster: `kubectl apply -f ~/kiranamart-sealing-key.yaml` before Sealed Secrets starts (or restart it after).
