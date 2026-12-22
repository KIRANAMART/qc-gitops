# Google Maps on dev (KAN-268 STR-I2, sub-task KAN-303)

The admin web shows Google Maps in the store screens (pin) and searches addresses. Two keys, because Google can
limit a key either to websites or to IP addresses, not both:

| Key | Used by | Limited to | Kept in |
|---|---|---|---|
| `maps-browser-dev` | the browser, draws the map | our websites + Maps JavaScript API | plain value `GOOGLE_MAPS_BROWSER_KEY` (everybody can see it in the page, that is normal) |
| `maps-server-dev` | the admin web server, `GET /api/maps/address-search` | the server's IP + Geocoding API | **sealed** `GOOGLE_MAPS_SERVER_KEY` in `qc-admin-web-env` |

Without the browser key there is no map and staff type latitude and longitude. Without the server key the map
works and only the address search is missing. So this can be merged before the keys exist.

## 1. Project, billing, limits (Anish, ~10 minutes)
1. https://console.cloud.google.com -> project **kiranamart-dev** (the one of the Google sign-in, docs/google-sign-in.md).
2. **Billing**: link a billing account. Google Maps needs a card even inside the free monthly amount
   ([prices](https://developers.google.com/maps/billing-and-pricing/pricing)).
3. **Billing > Budgets & alerts**: budget of 100 rupees a month, alerts at 50, 90 and 100 %. A budget only sends
   emails, it does not stop anything; step 5 does.
4. **APIs & Services > Library**: enable **Maps JavaScript API** and **Geocoding API**. Nothing else yet
   (Places comes with KAN-306).
5. **APIs & Services > the API > Quotas**: set requests per day to 1,000 for both. This is the real stop.

## 2. Browser key
**APIs & Services > Credentials > Create credentials > API key**, name `maps-browser-dev`:
- Application restrictions: **Websites**, add
  - `https://admin.130-210-93-66.sslip.io`
  - `http://localhost:3000` (local `pnpm dev`)
- API restrictions: **Restrict key** -> only **Maps JavaScript API**.

## 3. Server key
Same way, name `maps-server-dev`:
- Application restrictions: **IP addresses**, add `130.210.93.66` (the dev server). Check that it is the address
  Google sees:
  ```bash
  kubectl -n kiranamart-dev exec deploy/qc-admin-web-web -- node -e "fetch('https://api.ipify.org').then(r=>r.text()).then(console.log)"
  ```
- API restrictions: only **Geocoding API**.

For the search on your laptop make a third key `maps-server-local` with your home IP and put it in `.env.local`
only. Never paste a server key in Git, chat or Jira.

## 4. Put them on dev (one PR)
```bash
cd /var/www/html/kiranamart/qc-gitops
git checkout main && git pull && git checkout -b KAN-303-google-maps-keys
read -rsp 'Server key: ' K; echo
kubectl create secret generic qc-admin-web-env -n kiranamart-dev --dry-run=client -o yaml \
  --from-literal=GOOGLE_MAPS_SERVER_KEY="$K" \
  | kubeseal -o yaml --merge-into platform/dev/sealed/qc-admin-web-env.sealed.yaml
unset K
```
`--merge-into` adds this one key, the others stay. Then paste the browser key in
`envs/dev/qc-admin-web/values.yaml` (`GOOGLE_MAPS_BROWSER_KEY`), run `scripts/validate.sh`, open the PR
`KAN-303: Google Maps keys for dev`. After the merge restart the app, because a pod reads secrets only at start:
```bash
kubectl -n kiranamart-dev rollout restart deploy/qc-admin-web-web
```
The secret scan may flag the browser key (`AIza...`). It is public on purpose: add only that finding's fingerprint
to `.gitleaksignore` and say so in the PR. Never do that for the server key.

## 5. Check
1. https://admin.130-210-93-66.sslip.io > Stores > Dark stores > Add store: a Google map without the words
   "For development purposes only".
2. Search an address, pick it: the pin moves, area and pincode are filled. Drag the pin, save.
3. Both keys are really limited. Each command must end in `REQUEST_DENIED`:
   ```bash
   read -rsp 'Key: ' K; echo   # once with the server key from your laptop, once with the browser key
   curl -s "https://maps.googleapis.com/maps/api/geocode/json?address=Pune&key=$K" | grep status; unset K
   ```
4. `pnpm test:e2e:dev stores` in qc-admin-web (e2e-dev/README.md).

| What you see | Reason |
|---|---|
| "The map didn't load" on the form | Browser console names it: `RefererNotAllowedMapError` = website missing in step 2, `ApiNotActivatedMapError` = step 1.4, `BillingNotEnabledMapError` = step 1.2 |
| "Address search isn't working right now" | `kubectl -n kiranamart-dev logs deploy/qc-admin-web-web \| grep 'address search failed'` shows Google's reason, mostly the IP of step 3 |
| No search box | `GOOGLE_MAPS_SERVER_KEY` is not in the secret, or the pod was not restarted |

## Good to know
- Pins need a **map id**. Empty `GOOGLE_MAPS_MAP_ID` uses Google's test id `DEMO_MAP_ID`. For production make a real
  one: Google Maps Platform > Map Management > Create map ID (JavaScript, Raster).
- Address results may be kept only within Google's
  [terms](https://cloud.google.com/maps-platform/terms/maps-service-terms). We save the pin that staff place for a
  store. Don't look up addresses in bulk to store the results.
- Production gets its own project and keys, limited to the real domain. Change the keys when someone leaves.
