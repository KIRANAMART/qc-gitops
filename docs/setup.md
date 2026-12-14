# Argo CD setup on the k3s dev cluster (KAN-38)

Run once, after the k3s node exists (KAN-35) and `kubectl get nodes` works from your laptop.
Ek baar chalana hai, jab k3s cluster ban jaye aur `kubectl` kaam kare.

## 1. GitHub OAuth app (for Argo CD login)
GitHub > KIRANAMART org > Settings > Developer settings > OAuth Apps > New OAuth App
- Homepage URL: `https://argocd.dev.<domain>`
- Authorization callback URL: `https://argocd.dev.<domain>/api/dex/callback`
Copy the Client ID, generate a Client secret. If the org restricts third-party apps, approve the app
(Org > Settings > Third-party access).

## 2. Domain
Until the real domain exists, replace `dev.kiranamart.example` in these 3 files with your domain
(or use `<node-ip>.nip.io` for a quick test, e.g. `dev.140.1.2.3.nip.io`):
`envs/dev/env.yaml`, `bootstrap/argocd/argocd-cm.yaml` (url), `bootstrap/argocd/ingress.yaml` (host).
DNS: `*.dev` A record to the k3s node IP (qc-infra-terraform `DNS_RECORDS_DEV`), Cloudflare proxied (TLS).

## 3. Install Argo CD + GitHub login secret
```bash
cd /var/www/html/kiranamart/qc-gitops
kubectl apply --server-side -k bootstrap/argocd
kubectl -n argocd create secret generic argocd-dex-github \
  --from-literal=clientID='<client id>' --from-literal=clientSecret='<client secret>'
kubectl -n argocd label secret argocd-dex-github app.kubernetes.io/part-of=argocd
kubectl -n argocd rollout restart deploy/argocd-dex-server deploy/argocd-server
kubectl -n argocd rollout status deploy/argocd-server
```

## 4. App of apps (one time). From here on Git is the source of truth
```bash
kubectl apply -f bootstrap/root-app.yaml
kubectl -n argocd get applications   # root, argocd, qc-backend-dev, qc-admin-web-dev, ...
```

## 5. App secrets (until External Secrets Operator)
```bash
kubectl create ns kiranamart-dev --dry-run=client -o yaml | kubectl apply -f -
kubectl -n kiranamart-dev create secret generic qc-admin-web-env \
  --from-literal=AUTH_SESSION_SECRET="$(openssl rand -base64 48)" \
  --from-literal=MOCK_ADMIN_EMAIL='...' --from-literal=MOCK_ADMIN_PHONE='...' --from-literal=MOCK_ADMIN_PASSWORD='...'
kubectl -n kiranamart-dev create secret generic qc-backend-env \
  --from-literal=APP_KEY="base64:$(openssl rand -base64 32)" --from-literal=DB_HOST=... --from-literal=DB_PASSWORD=...
```

## 6. Optional: instant sync with a GitHub webhook
qc-gitops > Settings > Webhooks > Add: `https://argocd.dev.<domain>/api/webhook`, content type JSON, push events.
Without it Argo CD polls every 60-75 s.

## Checks (acceptance criteria)
| AC | How to check |
|---|---|
| Image tag change syncs in < 3 min | Change `image.tag` in `envs/dev/qc-admin-web/values.yaml`, merge, then `kubectl -n kiranamart-dev get deploy qc-admin-web-web -o jsonpath='{..image}'` within 3 min |
| UI needs GitHub login | Open `https://argocd.dev.<domain>`: only "Log in via GitHub"; no admin user (`admin.enabled: false`) |
| Manual kubectl changes are reverted | `kubectl -n kiranamart-dev scale deploy qc-admin-web-web --replicas=3`; within seconds Argo CD sets it back to 1 (selfHeal) |

## Emergency access without GitHub
`argocd login --core` uses your kubeconfig directly (no UI login needed), e.g. `argocd app list --core`.
