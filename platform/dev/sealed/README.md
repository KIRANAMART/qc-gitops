# Sealed secrets (dev)

Only `SealedSecret` files go here (`*.sealed.yaml`), made with `kubeseal` (docs/secrets.md).
A plain `kind: Secret` must never be committed; gitleaks and the review stop it.
