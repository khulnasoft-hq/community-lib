# KhulnaSoft Community Lib

Reusable automation for KhulnaSoft community repositories — discussion labeling, incident publishing, and source link checks.

## Composite actions

| Action | Purpose |
|---|---|
| `actions/discussion-type-labeler` | Auto-labels discussions by category (`type:*`) and title keywords (`incident`, `type:bug`) |
| `actions/create-incident-discussion` | Publishes an incident report to Announcements with `incident`, `severity:SEV*`, `status:*` labels |
| `actions/check-discussion-sources` | Verifies external links in recent discussions still resolve (non-blocking) |

## Reusable workflows

Call these from any repo in the org:

```yaml
jobs:
  label:
    uses: khulnasoft-hq/community-lib/.github/workflows/discussion-labeler.yml@main
    with:
      owner: khulnasoft-hq
      repo: community
```

| Workflow | Trigger examples |
|---|---|
| `discussion-labeler.yml` | `schedule` (cron) or `workflow_dispatch` |
| `incident-discussion.yml` | `workflow_dispatch` with inputs (title, severity, summary, status) |
| `source-check.yml` | `schedule` (weekly recommended) |

## Scripts

Standalone versions live in `scripts/` — usable locally with `gh` authenticated:

```bash
bash scripts/discussion-labeler.sh khulnasoft-hq community
bash scripts/create-incident-discussion.sh khulnasoft-hq community "API outage" SEV2 "Summary..." investigating
bash scripts/check-discussion-sources.sh khulnasoft-hq community
```

## Labels managed

`type:announcement`, `type:general`, `type:question`, `type:idea`, `type:show-and-tell`, `type:poll`, `type:bug`, `incident`, `severity:SEV1`–`SEV4`, `status:resolved`

## Requirements

- `GITHUB_TOKEN` with `discussions: write` (labeler/incident) or `discussions: read` (source check)
- `gh` CLI + `jq` on the runner (preinstalled on `ubuntu-latest`)
