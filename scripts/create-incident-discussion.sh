#!/usr/bin/env bash
# create-incident-discussion.sh — publish an incident report as a discussion.
# Usage: create-incident-discussion.sh <owner> <repo> <title> <severity> <summary> [status] [repo-node-id optional]
# severity: SEV1|SEV2|SEV3|SEV4   status: investigating|identified|monitoring|resolved (default: investigating)
set -euo pipefail

OWNER="${1:?owner required}"
REPO="${2:?repo required}"
TITLE="${3:?title required}"
SEVERITY="${4:?severity required (SEV1-SEV4)}"
SUMMARY="${5:?summary required}"
STATUS="${6:-investigating}"

case "$SEVERITY" in SEV1|SEV2|SEV3|SEV4) ;; *) echo "severity must be SEV1-SEV4" >&2; exit 1;; esac
case "$STATUS" in investigating|identified|monitoring|resolved) ;; *) echo "bad status" >&2; exit 1;; esac

ensure_label() {
  gh label create "$1" --repo "${OWNER}/${REPO}" --color "$2" --description "$3" --force >/dev/null 2>&1 || true
}
ensure_label "incident"        "B60205" "Incident / outage report"
ensure_label "severity:SEV1"   "B60205" "Critical incident"
ensure_label "severity:SEV2"   "D93F0B" "High severity incident"
ensure_label "severity:SEV3"   "FBCA04" "Medium severity incident"
ensure_label "severity:SEV4"   "0E8A16" "Low severity incident"
ensure_label "status:resolved" "1D76DB" "Incident resolved"

REPO_ID=$(gh api "repos/${OWNER}/${REPO}" --jq .node_id)

# find Announcements category id
CAT_ID=$(gh api graphql -f query='query($owner:String!,$name:String!){ repository(owner:$owner,name:$name){ discussionCategories(first:20){nodes{id name}} } }' \
  -F owner="$OWNER" -F name="$REPO" --jq '.data.repository.discussionCategories.nodes[] | select(.name=="Announcements") | .id')
[ -z "$CAT_ID" ] && CAT_ID=$(gh api graphql -f query='query($owner:String!,$name:String!){ repository(owner:$owner,name:$name){ discussionCategories(first:20){nodes{id name}} } }' \
  -F owner="$OWNER" -F name="$REPO" --jq '.data.repository.discussionCategories.nodes[0].id')

LABEL_IDS=$(gh api graphql -f query='query($owner:String!,$name:String!){ repository(owner:$owner,name:$name){ labels(first:100){nodes{id name}} } }' \
  -F owner="$OWNER" -F name="$REPO" \
  --jq '.data.repository.labels.nodes | map(select(.name=="incident" or .name=="severity:'$SEVERITY'" or .name=="status:'$STATUS'")) | .[].id' | jq -R . | jq -sc 'map(select(length>0))')

BODY="**Severity:** \`${SEVERITY}\` · **Status:** \`${STATUS}\`

${SUMMARY}

---
*Posted by KhulnaSoft incident automation. Updates will be posted in this thread.*"

DISCUSSION=$(jq -n --arg repo "$REPO_ID" --arg cat "$CAT_ID" --arg title "[Incident] ${TITLE}" --arg body "$BODY" \
  '{query:"mutation($repo:ID!,$cat:ID!,$title:String!,$body:String!){ createDiscussion(input:{repositoryId:$repo,categoryId:$cat,title:$title,body:$body}){ discussion{id number url} } }", variables:{repo:$repo,cat:$cat,title:$title,body:$body}}' \
  | gh api graphql --input - --jq '.data.createDiscussion.discussion')

DISC_ID=$(echo "$DISCUSSION" | jq -r .id)
if [ "$LABEL_IDS" != "[]" ] && [ -n "$LABEL_IDS" ]; then
  jq -n --arg id "$DISC_ID" --argjson labels "$LABEL_IDS" \
    '{query:"mutation($id:ID!,$labels:[ID!]!){ addLabelsToLabelable(input:{labelableId:$id,labelIds:$labels}){ clientMutationId } }", variables:{id:$id,labels:$labels}}' \
    | gh api graphql --input - >/dev/null
fi

echo "$DISCUSSION" | jq .
