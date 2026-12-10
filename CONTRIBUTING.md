# Contributing to KiranaMart

These rules apply to every repository in the KIRANAMART organisation (Jira ticket KAN-15).

## 1. Every change starts from a Jira ticket
Jira project: **KAN** on kiranamartshop.atlassian.net. No ticket, no branch.

## 2. Branch name
```
KAN-123-short-name
```
- Create it from the Jira ticket (**Create branch** in the Development panel), or by hand with the same pattern.
- Lowercase letters, numbers and hyphens only after the key.
- Branch off `main`. Keep branches short-lived (merge within 2-3 days).

## 3. Commit messages
```
KAN-123: add login page
```
Start every commit with the ticket key, so Jira shows it on the ticket.

## 4. Pull request
- Title: `KAN-123: Short title`, the same key as the branch.
- Fill the PR template. Paste the acceptance criteria that the bot posts, and tick each one only when it is really done.
- Tick every Definition of Done item.
- At least 1 approving review from a code owner. Reviews happen within 1 working day.
- Squash merge into `main`. The branch is deleted after merge.

## 5. Automatic PR checks (must all be green to merge)
| Check | What it verifies |
|---|---|
| Jira key in branch and title | Branch is `KAN-123-…`, PR title starts with `KAN-123: ` |
| Jira acceptance criteria ticked | The ticket exists, and every acceptance criterion from Jira is ticked in the PR description |
| Definition of Done ticked | Every item in the PR template's Definition of Done is ticked |
| Secret scan (gitleaks) | No keys, passwords or tokens in the new commits |
| Lint / tests / build | Added per repo when its code lands (ticket CI-1) |

## 6. Never
- Push directly to `main`.
- Commit secrets. Use AWS Secrets Manager; local values go in `.env` (ignored by Git).
- Merge your own PR without a review.

See also: [Working agreement and Definition of Done](https://github.com/KIRANAMART/qc-ci-templates/blob/main/WORKING_AGREEMENT.md).
