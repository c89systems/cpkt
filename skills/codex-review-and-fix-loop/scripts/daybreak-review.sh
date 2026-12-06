#!/usr/bin/env bash
set -euo pipefail

usage() {
  printf '%s\n' 'Usage: daybreak-review.sh --base <default-branch> [--from-scratch] [--output-last-message <file>]'
}

fail() {
  printf 'daybreak-review: %s\n' "$*" >&2
  exit 2
}

base_branch=
from_scratch=0
review_result=
while [[ $# -gt 0 ]]; do
  case $1 in
    --base)
      [[ $# -ge 2 && -n $2 ]] || fail '--base requires a local default branch'
      base_branch=$2
      shift 2
      ;;
    --from-scratch)
      from_scratch=1
      shift
      ;;
    --output-last-message)
      [[ $# -ge 2 && -n $2 ]] || fail '--output-last-message requires a file path'
      review_result=$2
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *) fail "unknown argument: $1" ;;
  esac
done
[[ -n $base_branch ]] || fail 'pass the resolved default branch with --base'

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
rubric="$script_dir/../references/upstream-codex/rubric.md"
[[ -r $rubric && -s $rubric ]] || fail "cannot read the Codex review rubric: $rubric"

repo_root=$(git rev-parse --show-toplevel) || fail 'run the review inside the selected Git checkout'
cd -- "$repo_root"
base_tip=$(git show-ref --verify --hash "refs/heads/$base_branch") ||
  fail "the resolved default branch has no local commit: $base_branch"
head_commit=$(git rev-parse --verify HEAD)

if [[ $from_scratch -eq 1 ]]; then
  [[ $(git rev-parse --is-shallow-repository) == false ]] ||
    fail 'from-scratch review requires complete Git history'
  comparison=$(git rev-list --max-parents=0 "$base_tip")
  [[ -n $comparison && $comparison != *$'\n'* ]] ||
    fail "expected one root commit on $base_branch"
  scope=from-scratch
else
  comparison=$(git merge-base "$head_commit" "$base_tip") ||
    fail "HEAD and $base_branch have no merge base"
  scope=normal
fi

printf 'Review scope=%s default_branch=%s default_tip=%s comparison=%s HEAD=%s\n' \
  "$scope" "$base_branch" "$base_tip" "$comparison" "$head_commit" >&2
printf -v prompt '%s\n' \
  "Review the changes in this checkout against the resolved default branch '$base_branch' in $scope scope." \
  "Start with git diff $comparison -- to inspect the changes. HEAD at launch was $head_commit." \
  'Run focused commands and tests as needed through the normal project entrypoints. Limit writes to generated test and build outputs in this checkout.' \
  'Remove the temporary files and scratch directories you create for the review before returning. Preserve reusable outputs from normal build and test commands.' \
  'Preserve source files, the Git index, and refs. Do not fix findings, send notifications, or create another checkout.' \
  'Return prioritized findings in the JSON format required by the review rubric.'

codex_args=(exec -c model=gpt-6-sol -c model_reasoning_effort=high
  --enable cli_daybreak -c daybreak=true
  -c "model_instructions_file=$rubric"
  --sandbox workspace-write -c sandbox_workspace_write.network_access=true
  -c approval_policy=never -c web_search=disabled
  --disable multi_agent --disable multi_agent_v2)
if [[ -n $review_result ]]; then
  codex_args+=(--output-last-message "$review_result")
fi
exec codex "${codex_args[@]}" -- "$prompt"
