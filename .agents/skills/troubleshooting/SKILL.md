---
name: troubleshooting
description: >-
  Symptom to cause to fix for build, CI, and runtime failures, plus the
  pre-commit checklist. Use when something is broken or before opening a
  pull request.
---

# Troubleshooting

## Before a pull request

- [ ] Conventional Commit message.
- [ ] `just lint` — shellcheck on every tracked script.
- [ ] `just check` — Justfile syntax.
- [ ] `just test-unit` — the suite.
- [ ] `just validate-brewfiles` / `just validate-flatpaks` if those changed.
- [ ] `just build` if the image changed.

CI runs the same checks; running them locally only makes the pull request quiet.

## Build

| Symptom | Cause | Fix |
|---|---|---|
| `bootc container lint` fails on a nonempty `/run` | a script wrote to `/run` into an image layer | remove it in `90-cleanup.sh`; that phase deliberately does not mount `/run` as tmpfs |
| a third-party repository is live in the final image | a script enabled it and did not disable it | use `copr_install_isolated`, or disable it explicitly |
| the package layer rebuilds on every overlay edit | packages drifted into the overlay phase | keep packages in `20-packages-and-services.sh` |
| hadolint flags the Containerfile | a rule in `.github/hadolint.yaml` | fix it, or add a suppression with a reason |

## CI

| Symptom | Cause | Fix |
|---|---|---|
| `validate` never runs | branch protection names a check no workflow produces | the context must be exactly `validate` |
| Renovate logs a skip and opens nothing | `RENOVATE_TOKEN` is not set | expected; set the secret to turn Renovate on |
| Renovate fails on `Validate RENOVATE_TOKEN` | the token is expired or lacks the `workflow` scope | recreate the token |
| the promotion PR never opens | `stable` does not exist, or the weekly Tuesday window has not come yet | create the branch, or run Promote main to stable from the Actions tab to open one now |
| the promotion PR will not merge | `stable` requires an approval | set required approvals to 0 |
| an issue titled `ci: testing→main promotion conflict` opens | the shared promote workflow in `projectbluefin/actions` files that fixed title for *any* failure of its promote job, conflict or not — common causes are `GraphQL: GitHub Actions is not permitted to create or approve pull requests (createPullRequest)` (`can_approve_pull_request_reviews: false` on repo or org Actions settings, panora #2) or a transient 5xx from `gh` | open the linked run's failed job (`Build and maintain squash promotion PR`). If it failed on `createPullRequest`, enable **Allow GitHub Actions to create and approve pull requests** in **Settings → Actions → General → Workflow permissions** (and on an organization-owned repo, enable the same checkbox in **Organization Settings → Actions → General → Workflow permissions** first if the repo API returns `409 Conflict`; `default_workflow_permissions=read` may stay `read` because every workflow declares explicit `permissions:`). Then re-run `promote-main-to-stable.yml`; the next green run repairs any branch drift and closes the issue automatically |
| a Renovate PR waits forever | auto-merge is off | enable it in Settings |

## Runtime

The two most common first-boot surprises — no Flatpaks, and no `brew` — are in
the README's Troubleshooting section.

| Symptom | Cause | Fix |
|---|---|---|
| `ujust` shows no custom commands | `60-custom.just` was not written or imported | check that `10-overlay.sh` copied the recipes |

## Capturing what you learned

When a fix here was non-obvious, put it in the skill that owns the area, in the
same pull request. That is the only home for durable learning.
