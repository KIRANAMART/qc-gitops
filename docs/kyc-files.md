# KYC files of vendors on dev (KAN-322)

GST certificates, PAN cards, bank proofs and so on lie in the private bucket `kiranamart-dev-media`, folder
`vendor-applications/`. Nobody can open the bucket without a signed link, and a link ends after 5 minutes.

| Who | How |
|---|---|
| Vendor portal | its **server** gets a signed link from the backend and sends the file to the bucket |
| Backend | checks size and type, saves the checked copy |
| Admin web | its **server** opens the link and passes the file to the browser, so staff never see the storage address |

Settings: `envs/dev/qc-backend/values.yaml` (`VENDOR_DOCUMENTS_DISK`, `MEDIA_*`). The key is the storage-only user of
the nightly backup (`object-storage-s3`, docs/data-services.md); its Oracle policy must include `kiranamart-dev-media`
(qc-infra-terraform `docs/object-storage.md`, step 3).

## Check the bucket (once after the merge, and after a new key)

Needs the SSH tunnel + KUBECONFIG. It writes a small file, opens it with a signed link, tries without the signature,
and deletes the file:

```bash
kubectl -n kiranamart-dev exec deploy/qc-backend-api -- php artisan tinker --execute='
$disk = Storage::disk("media"); $key = "vendor-applications/check.txt";
$disk->put($key, "ok");
$url = $disk->temporaryUrl($key, now()->addMinutes(5), ["ResponseContentType" => "application/pdf"]);
$signed = Http::get($url); $bare = Http::get(strtok($url, "?"));
$disk->delete($key);
echo "signed ", $signed->status(), " ", $signed->body(), " ", $signed->header("Content-Type"), PHP_EOL;
echo "without signature ", $bare->status(), PHP_EOL;'
```

Expected: `signed 200 ok application/pdf`, then `without signature` with 401, 403 or 404. **200 there means the bucket is
public: switch it to private at once.**

| You see | Reason |
|---|---|
| `AccessDenied` or 403 on `put` | the policy of the storage user has no `kiranamart-dev-media` |
| `SignatureDoesNotMatch` | wrong key, or `MEDIA_REGION` is not the region of the bucket |
| `InvalidArgument` or `NotImplemented` that names `x-amz-acl` | Oracle refuses the "private" header that Laravel sends with every file: tell Claude, it needs a small backend change |
| `signed 200 ok text/plain` | Oracle ignores the content type in the link. Fine: checked files are saved with the right type |

## No CORS rule (KAN-324)

CORS is only needed when a browser sends files to the bucket itself. Oracle Object Storage has no CORS setting for a
bucket (Oracle's SDK 2.195.1 has no such field), so the vendor portal's **server** sends the file. The browser only talks
to `https://vendor.<domain>`, and nobody has to change the bucket.

Test it from the browser to the bucket, in qc-vendor-web (`e2e-dev/README.md`): `pnpm test:e2e:dev vendor-registration`.

| The upload box says | Look here |
|---|---|
| "We couldn't save the file" | `kubectl -n kiranamart-dev logs deploy/qc-vendor-web-web \| grep "document upload"`: `storage answered 403` = key or policy, see the table above; `failed TypeError` or `TimeoutError` = the pod can't reach the storage address |
| "The upload stopped", only for large files on slow internet | Traefik v3 ends a request after 60 seconds by default (`respondingTimeouts.readTimeout`). 5 MB in 60 seconds needs about 0.7 Mbit/s. Not changed so far |

## Turn it off again

`VENDOR_DOCUMENTS_DISK: local` keeps files in the API pod. They are **lost** when the pod restarts, and files already in
the bucket can't be opened until it is `media` again.
