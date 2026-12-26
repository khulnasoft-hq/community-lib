#!/usr/bin/env bash
# check-discussion-sources.sh — verify external links in recent discussions still resolve.
# Usage: check-discussion-sources.sh <owner> <repo> [max-discussions] [max-links-per-discussion]
set -uo pipefail

OWNER="${1:?owner required}"
REPO="${2:?repo required}"
MAX_DISC="${3:-20}"
MAX_LINKS="${4:-10}"

DATA=$(gh api graphql -f query='
query($owner:String!,$name:String!,$first:Int!){
  repository(owner:$owner,name:$name){
    discussions(first:$first, orderBy:{field:UPDATED_AT, direction:DESC}){
      nodes{ number title url body }
    }
  }
}' -F owner="$OWNER" -F name="$REPO" -F first="$MAX_DISC")

FAILED=0
TOTAL=0

echo "## Discussion source link check" >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
echo "" >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"

# Iterate discussions
echo "$DATA" | jq -c '.data.repository.discussions.nodes[]' | while read -r disc; do
  num=$(echo "$disc" | jq -r .number)
  title=$(echo "$disc" | jq -r .title)
  url=$(echo "$disc" | jq -r .url)
  links=$(echo "$disc" | jq -r .body | grep -oE 'https?://[^)"'"'"' >]+' | sort -u | head -"$MAX_LINKS")
  [ -z "$links" ] && continue
  echo "### Discussion #$num — $title" >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
  while IFS= read -r link; do
    [ -z "$link" ] && continue
    TOTAL=$((TOTAL+1))
    code=$(curl -s -o /dev/null -w '%{http_code}' -L --max-time 15 -A 'KhulnaSoft-LinkCheck/1.0' "$link" || echo "000")
    if [ "$code" -ge 400 ] || [ "$code" = "000" ]; then
      FAILED=$((FAILED+1))
      echo "- ❌ \`$code\` $link" >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
      echo "BROKEN|$num|$link|$code"
    else
      echo "- ✅ \`$code\` $link" >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
    fi
  done <<< "$links"
  echo "" >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
done

echo "Link check complete (failures are non-blocking warnings)."
