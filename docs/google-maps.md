# Google Maps on dev (KAN-268 + KAN-303 admin web, KAN-270 + KAN-306 customer web, KAN-325 vendor web)

The admin web shows Google Maps in the store screens (pin) and searches addresses. The customer web shows the map
under the delivery pin, searches places while typing and finds the address of a point. The vendor web shows the map with
the pin and the delivery circle of a shop location and searches its address while typing. Google can limit a key
either to websites or to IP addresses, not both, so there is one browser key and one server key per app:

| Key | Used by | Limited to | Kept in |
|---|---|---|---|
| `maps-browser-dev` | the browser, draws the map | our websites + Maps JavaScript API | plain value `GOOGLE_MAPS_BROWSER_KEY` (everybody can see it in the page, that is normal) |
| `maps-server-dev` | the admin web server, `GET /api/maps/address-search` | the server's IP + Geocoding API | **sealed** `GOOGLE_MAPS_SERVER_KEY` in `qc-admin-web-env` |
| `maps-server-shop-dev` | the customer web server, `/api/places/*` | the server's IP + Places API (New) + Geocoding API | **sealed** `GOOGLE_MAPS_SERVER_KEY` in `qc-customer-web-env` |
| `maps-server-vendor-dev` | the vendor web server, `/api/places/*` | the server's IP + Places API (New) | **sealed** `GOOGLE_MAPS_SERVER_KEY` in `qc-vendor-web-env` |

Without the browser key there is no map and staff and vendors type latitude and longitude. Without the server key the map
works and only the address search is missing. On the customer web the pin step then has no map, and the search
uses a short test list of areas ("Test list" under the results). So this can be merged before the keys exist.

## 1. Project, billing, limits (Anish, ~10 minutes)
1. https://console.cloud.google.com -> project **kiranamart-dev** (the one of the Google sign-in, docs/google-sign-in.md).
2. **Billing**: link a billing account. Google Maps needs a card even inside the free monthly amount
   ([prices](https://developers.google.com/maps/billing-and-pricing/pricing)).
3. **Billing > Budgets & alerts**: budget of 100 rupees a month, alerts at 50, 90 and 100 %. A budget only sends
   emails, it does not stop anything; step 5 does.
4. **APIs & Services > Library**: enable **Maps JavaScript API**, **Geocoding API** and **Places API (New)** (not the
   old "Places API"). Nothing else.
5. **APIs & Services > the API > Quotas**: set requests per day to 300 for each (Places API (New):
   **AutocompletePlacesRequest** and **GetPlaceRequest**). That stays inside the free 10,000 a month per API.
   This is the real stop. All keys of the project share these numbers.

## 2. Browser key
**APIs & Services > Credentials > Create credentials > API key**, name `maps-browser-dev`:
- Application restrictions: **Websites**, add
  - `https://admin.130-210-93-66.sslip.io`
  - `https://shop.130-210-93-66.sslip.io`
  - `https://vendor.130-210-93-66.sslip.io`
  - `http://localhost:3000` (local `pnpm dev`)
- API restrictions: **Restrict key** -> only **Maps JavaScript API**.

## 3. Server keys
Same way, name `maps-server-dev`:
- Application restrictions: **IP addresses**, add `130.210.93.66` (the dev server). Check that it is the address
  Google sees:
  ```bash
  kubectl -n kiranamart-dev exec deploy/qc-admin-web-web -- node -e "fetch('https://api.ipify.org').then(r=>r.text()).then(console.log)"
  ```
- API restrictions: only **Geocoding API**.

Then `maps-server-shop-dev` for the customer web: same IP, API restrictions **Places API (New)** and
**Geocoding API**. And `maps-server-vendor-dev` for the vendor web: same IP, API restriction only
**Places API (New)**. Keys of their own, so each app can do only what it needs and one key can be replaced alone.

For the search on your laptop make another key `maps-server-local` with your home IP and put it in `.env.local`
only. Never paste a server key in Git, chat or Jira.

## 4. Put them on dev (one PR)
Admin web:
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
`envs/dev/qc-admin-web/values.yaml` (`GOOGLE_MAPS_BROWSER_KEY`).

Customer web: it has no sealed secret yet, so this command **makes the file**. If the file is already there, use
`--merge-into platform/dev/sealed/qc-customer-web-env.sealed.yaml` as above instead of `>`, or its other keys are lost.
```bash
read -rsp 'Shop server key: ' K; echo
kubectl create secret generic qc-customer-web-env -n kiranamart-dev --dry-run=client -o yaml \
  --from-literal=GOOGLE_MAPS_SERVER_KEY="$K" \
  | kubeseal -o yaml > platform/dev/sealed/qc-customer-web-env.sealed.yaml
unset K
```
Paste the same browser key in `envs/dev/qc-customer-web/values.yaml`.

Vendor web: the same, also a new file (if it is already there, use `--merge-into`):
```bash
read -rsp 'Vendor server key: ' K; echo
kubectl create secret generic qc-vendor-web-env -n kiranamart-dev --dry-run=client -o yaml \
  --from-literal=GOOGLE_MAPS_SERVER_KEY="$K" \
  | kubeseal -o yaml > platform/dev/sealed/qc-vendor-web-env.sealed.yaml
unset K
```
Paste the same browser key in `envs/dev/qc-vendor-web/values.yaml`.

Run `scripts/validate.sh`, open the PR `KAN-303: Google Maps keys for dev`. After the merge restart the apps, because
a pod reads secrets only at start:
```bash
kubectl -n kiranamart-dev rollout restart deploy/qc-admin-web-web deploy/qc-customer-web-web deploy/qc-vendor-web-web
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
5. https://shop.130-210-93-66.sslip.io > delivery location in the header (it opens by itself on a first
   visit): type a street, "Google Maps" stands under the results
   and not "Test list". Pick one: the map opens there. "Use my current location" names your own area.
6. `pnpm test:e2e:dev location` in qc-customer-web: 4 passed, none skipped.
7. https://vendor.130-210-93-66.sslip.io > Locations > Add location (as the owner of an approved shop): search the
   street, pick it, the pin and the 3 km circle are there. Move the radius, drag the pin, save.
8. `pnpm test:e2e:dev vendor-locations` in qc-vendor-web: 7 passed, none skipped.

| What you see | Reason |
|---|---|
| "The map didn't load" on the form | Browser console names it: `RefererNotAllowedMapError` = website missing in step 2, `ApiNotActivatedMapError` = step 1.4, `BillingNotEnabledMapError` = step 1.2 |
| "Address search isn't working right now" | `kubectl -n kiranamart-dev logs deploy/qc-admin-web-web \| grep 'address search failed'` shows Google's reason, mostly the IP of step 3 |
| Customer web: "Test list" under the results | `GOOGLE_MAPS_SERVER_KEY` is not in `qc-customer-web-env`, or the pod was not restarted |
| Customer web: place search doesn't work | `kubectl -n kiranamart-dev logs deploy/qc-customer-web-web \| grep '^google .* failed'` shows Google's reason: API not enabled, not allowed for the key, or wrong IP |
| Vendor web: "Couldn't search now" | `kubectl -n kiranamart-dev logs deploy/qc-vendor-web-web \| grep 'address search failed'` shows Google's reason |
| Admin or vendor web: no search box | `GOOGLE_MAPS_SERVER_KEY` is not in the secret, or the pod was not restarted |

## Good to know
- Pins need a **map id**. Empty `GOOGLE_MAPS_MAP_ID` uses Google's test id `DEMO_MAP_ID`. For production make a real
  one: Google Maps Platform > Map Management > Create map ID (JavaScript, Raster).
- Address results may be kept only within Google's
  [terms](https://cloud.google.com/maps-platform/terms/maps-service-terms). We save the pin that staff place for a
  store. Don't look up addresses in bulk to store the results.
- Before real customers use the shop: Google's terms ask for public Terms of Use and a Privacy Policy that mention
  Google Maps and link to Google's own. We have no such pages yet.
- Google allows place ids to be kept, but latitude and longitude from its answers only up to 30 days. The customer web
  keeps the point a customer confirms on the map with their address. Have this checked before going live.
- Production gets its own project and keys, limited to the real domain. Change the keys when someone leaves.
