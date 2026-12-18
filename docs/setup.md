# Argo CD setup on the k3s dev cluster (KAN-38, KAN-35)

Run once, after the k3s node exists and `kubectl get nodes` works from your laptop through the SSH tunnel
(qc-infra-terraform `docs/k3s.md`). Ek baar chalana hai, jab k3s cluster ban jaye aur `kubectl` kaam kare.

## 1. Domain (free, until a real domain is bought)
The apply run summary in qc-infra-terraform shows `dev domain`, e.g. `140-1-2-3.sslip.io` (sslip.io resolves
`anything.140-1-2-3.sslip.io` to 140.1.2.3; Let's Encrypt issues real certificates for it).
Replace the placeholder in all files with one command, then open a PR with the change:
```bash
cd /var/www/html/kiranamart/qc-gitops
D=140-1-2-3.sslip.io   # your dev domain
grep -rl 'dev.kiranamart.example' envs bootstrap platform | xargs sed -i "s/dev\.kiranamart\.example/$D/g"
git diff --stat   # env.yaml, argocd-cm.yaml, ingress.yaml, sample-whoami.yaml
```
Hosts become `argocd.<D>`, `whoami.<D>`, `admin.<D>`, `shop.<D>`, `vendor.<D>`, `api.<D>`.
With a real domain later: same command with the new domain, plus Cloudflare DNS records (qc-infra-terraform `DNS_RECORDS_DEV`).

## 2. GitHub OAuth app (for Argo CD login)
GitHub > KIRANAMART org > Settings > Developer settings > OAuth Apps > New OAuth App
- Homepage URL: `https://argocd.<D>`
- Authorization callback URL: `https://argocd.<D>/api/dex/callback`
Copy the Client ID, generate a Client secret. If the org restricts third-party apps, approve the app
(Org > Settings > Third-party access).

## 3. Install Argo CD, then the app of apps
```bash
kubectl apply --server-side -k bootstrap/argocd
kubectl -n argocd rollout status deploy/argocd-server
kubectl apply -f bootstrap/root-app.yaml
kubectl -n argocd get applications   # root, argocd, cert-manager, sealed-secrets, platform-dev, qc-*-dev
```
From here on Git is the source of truth. cert-manager and Sealed Secrets install first, then `platform-dev`.

## 4. GitHub login secret, sealed (needs kubeseal, docs/secrets.md)
```bash
read -rp 'client id: ' CID; read -rsp 'client secret: ' CS; echo
kubectl create secret generic argocd-dex-github -n argocd \
  --from-literal=clientID="$CID" --from-literal=clientSecret="$CS" --dry-run=client -o yaml \
  | kubectl label --local -f - app.kubernetes.io/part-of=argocd -o yaml \
  | kubeseal -o yaml > platform/dev/sealed/argocd-dex-github.sealed.yaml
unset CID CS
```
Commit it in a PR. After merge Argo CD creates the Secret; then
`kubectl -n argocd rollout restart deploy/argocd-dex-server deploy/argocd-server`.
Until then use the CLI without the UI: `argocd app list --core`.

## 5. App secrets
Same way (docs/secrets.md): `qc-admin-web-env`, `qc-backend-env` in namespace `kiranamart-dev`, files in `platform/dev/sealed/`.

## 6. Optional: instant sync with a GitHub webhook
qc-gitops > Settings > Webhooks > Add: `https://argocd.<D>/api/webhook`, content type JSON, push events.
Without it Argo CD polls every 60-75 s.

## Checks (acceptance criteria)
| AC | How to check |
|---|---|
| Image tag change syncs in < 3 min | Change `image.tag` in `envs/dev/qc-admin-web/values.yaml`, merge, then `kubectl -n kiranamart-dev get deploy qc-admin-web-web -o jsonpath='{..image}'` within 3 min |
| (KAN-35) Sample app over HTTPS | `curl -sv https://whoami.<D>/ 2>&1 \| grep -E 'issuer\|HTTP/'`: issuer Let's Encrypt, HTTP 200 (`kubectl -n kiranamart-dev get certificate` shows READY True) |
| (KAN-35) Secrets in Git encrypted | `platform/dev/sealed/` holds only `kind: SealedSecret`; `scripts/validate.sh` fails on a plain Secret |
| UI needs GitHub login | Open `https://argocd.<D>`: only "Log in via GitHub"; no admin user (`admin.enabled: false`) |
| Manual kubectl changes are reverted | `kubectl -n kiranamart-dev scale deploy qc-admin-web-web --replicas=3`; within seconds Argo CD sets it back to 1 (selfHeal) |

## Emergency access without GitHub
`argocd login --core` uses your kubeconfig directly (no UI login needed), e.g. `argocd app list --core`.
