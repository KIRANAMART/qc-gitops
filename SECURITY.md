# Security policy

Report a security problem privately to the KiranaMart tech lead. Do not open a public issue.

- Never commit secrets. Use AWS Secrets Manager; local values go in `.env` (ignored by Git).
- Every PR is scanned for secrets (gitleaks). A finding blocks the merge.
- If a secret is committed by mistake, rotate it immediately. Deleting the commit is not enough.
