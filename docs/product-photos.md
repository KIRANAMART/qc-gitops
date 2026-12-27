# Photos of products, categories and brands on dev (KAN-381)

```
upload:  browser -> admin web (server) -> private bucket kiranamart-dev-media, folder catalog/
resize:  qc-backend worker, Horizon queue "media" -> catalog/images/<image>/<revision>/{thumb,card,full}.webp
shop:    browser -> Cloudflare cache -> Worker kiranamart-dev-images (only on a miss) -> bucket, folder catalog/images/
```

Originals and KYC files never leave through the CDN. Setting up the CDN: qc-infra-terraform `docs/image-cdn.md`. Rules
of the files: qc-backend `docs/media-library.md`.

| Setting (`envs/dev/qc-backend/values.yaml`) | Meaning |
|---|---|
| `CATALOG_MEDIA_DISK: media` | photos in the bucket. Key and endpoint are the ones of docs/kyc-files.md |
| `CATALOG_MEDIA_URL` | address of the CDN. Empty = signed links to the bucket, for 60 minutes |
| worker memory 768Mi | a photo of 25 megapixels needs about 240 MB |

## 1. After the merge: photos work

First the worker must work on the queue of the photos. That needs the backend of KAN-381; an older one starts Horizon
on dev without any queue:

```bash
kubectl -n kiranamart-dev exec deploy/qc-backend-worker -- php artisan horizon:supervisors
```

It must list `supervisor-1`, `supervisor-media` and `supervisor-files`. Then upload a photo in the admin web, Catalog > Media library. After about a minute "Working on it" becomes the picture.

| You see | Look here |
|---|---|
| "The image could not be saved" | the bucket refuses: the check and error table in docs/kyc-files.md |
| "Working on it" for minutes | the check above, then `kubectl -n kiranamart-dev logs deploy/qc-backend-worker --tail=50`, and `kubectl -n kiranamart-dev get pods` for `OOMKilled` |
| The upload stops, only on slow internet | Traefik ends a request after 60 seconds: 10 MB need about 1.4 Mbit/s. Send a smaller file |

Pictures uploaded before this change lie in the API pod and are lost. Upload them again.

## 2. Switch the CDN on

Set it up with qc-infra-terraform `docs/image-cdn.md` first. Then check it with a real picture:

```bash
CDN=https://kiranamart-dev-images.<name>.workers.dev      # no slash at the end
# address of a finished picture: Media library > open one > copy the image address, from /catalog/images/ to .webp
PIC=/catalog/images/<image>/<revision>/card.webp
for i in 1 2 3; do curl -sI "$CDN$PIC" | grep -iE '^(HTTP|cache-control|cf-cache-status)'; done
curl -s -o /dev/null -w '%{http_code}\n' "$CDN/vendor-applications/check.txt"      # 404
```

Expected: `200`, `cache-control: public, max-age=31536000, immutable`, and `cf-cache-status: HIT` from the second or
third call on. Then put the address in `CATALOG_MEDIA_URL` (PR). Argo CD restarts the backend, and all apps get the new
addresses. Lists that customers see are cached for up to 10 minutes.

## 3. End-to-end test

In qc-admin-web: `pnpm test:e2e:dev products` (`e2e-dev/README.md`). Without the CDN one of the six tests is skipped.

## Switch the CDN off

`CATALOG_MEDIA_URL: ""`. The shop goes back to signed links. Nothing in the bucket changes.
