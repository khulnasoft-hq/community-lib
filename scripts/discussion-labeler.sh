#!/usr/bin/env bash
# discussion-labeler.sh — auto-label discussions by category & title keywords.
# Usage: discussion-labeler.sh <owner> <repo> [gh-token]
set -euo pipefail

OWNER="${1:?owner required}"
REPO="${2:?repo required}"

repo_full="${OWNER}/${REPO}"

# category name -> label name
label_for_category() {
  case "$1" in
    "Announcements")  echo "type:announcement" ;;
    "General")        echo "type:general" ;;
    "Q&A")            echo "type:question" ;;
    "Ideas")          echo "type:idea" ;;
    "Show and tell")  echo "type:show-and-tell" ;;
    "Polls")          echo "type:poll" ;;
    *)                echo "" ;;
  esac
}

# extra keyword rules applied on top of the category label
keyword_label() {
  local title="$1"
  case "$title" in
    *"[Incident"*|*"incident"*|*"outage"*) echo "incident" ;;
    *"[Bug"*|*"bug report"*)                echo "type:bug" ;;
    *) echo "" ;;
  esac
}

DATA=$(gh api graphql -f query='
query($owner:String!,$name:String!){
  repository(owner:$owner,name:$name){
    labels(first:100){nodes{id name}}
    discussions(first:50, orderBy:{field:CREATED_AT, direction:DESC}){
      nodes{ id number title url
        category{name}
        labels(first:30){nodes{id name}}
      }
    }
  }
}' -F owner="$OWNER" -F name="$REPO")

echo "$DATA" | jq -r '
  .data.repository as $r |
  ($r.labels.nodes | map({key:.name, value:.id}) | from_entries) as $labelIds |
  $r.discussions.nodes[] |
  [ .id, .number, .title, (.category.name // ""),
    ([.labels.nodes[].name] | join(",")) ] | @tsv' > /tmp/discussions.tsv

ensure_label() {
  local name="$1" color="$2" desc="$3"
  gh label create "$name" --repo "$repo_full" --color "$color" --description "$desc" --force >/dev/null 2>&1 || true
}

# Pre-create the standard label set
ensure_label "type:announcement"  "5319E7" "Official announcements"
ensure_label "type:general"       "8A8D91" "General discussion"
ensure_label "type:question"      "1D76DB" "Question / Q&A"
ensure_label "type:idea"          "A2EEEF" "Feature idea"
ensure_label "type:show-and-tell" "0E8A16" "Project showcase"
ensure_label "type:poll"          "FBCA04" "Community poll"
ensure_label "type:bug"           "D73A4A" "Bug report"
ensure_label "incident"           "B60205" "Incident / outage report"

# Refresh label id map after ensuring labels exist
DATA=$(gh api graphql -f query='
query($owner:String!,$name:String!){
  repository(owner:$owner,name:$name){ labels(first:100){nodes{id name}} }
}' -F owner="$OWNER" -F name="$REPO")

label_id() { echo "$DATA" | jq -r --arg n "$1" '.data.repository.labels.nodes[] | select(.name==$n) | .id'; }

changed=0
while IFS=$'\t' read -r disc_id number title category existing; do
  desired=""
  cat_label="$(label_for_category "$category")"
  [ -n "$cat_label" ] && desired="$cat_label"
  kw_label="$(keyword_label "$title")"

  add_ids=""
  for lbl in $desired $kw_label; do
    [ -z "$lbl" ] && continue
    case ",$existing," in
      *",$lbl,"*) ;;  # already has it
      *)
        id="$(label_id "$lbl")"
        [ -n "$id" ] && add_ids="$add_ids $id"
        ;;
    esac
  done

  if [ -n "${add_ids// /}" ]; then
    add_ids=$(echo $add_ids)
    payload=$(jq -n --arg id "$disc_id" --argjson labels "$(echo "$add_ids" | tr ' ' '\n' | jq -R . | jq -sc .)" \
      '{query:"mutation($id:ID!,$labels:[ID!]!){ addLabelsToLabelable(input:{labelableId:$id,labelIds:$labels}){ clientMutationId } }", variables:{id:$id,labels:$labels}}')
    echo "$payload" | gh api graphql --input - >/dev/null
    echo "Labeled #$number ($title)"
    changed=$((changed+1))
  fi
done < /tmp/discussions.tsv

echo "Done. $changed discussion(s) labeled."
