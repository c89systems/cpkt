#!/usr/bin/env bash
set -euo pipefail

test_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
runner="$test_dir/../scripts/daybreak-review.sh"
REVIEW_TEST_ROOT=$(git rev-parse --show-toplevel)
export REVIEW_TEST_ROOT

fail() {
  printf 'Daybreak review test: %s\n' "$*" >&2
  exit 1
}

git() {
  case "$*" in
    'rev-parse --show-toplevel') printf '%s\n' "$REVIEW_TEST_ROOT" ;;
    'show-ref --verify --hash refs/heads/main') printf '%s\n' default-tip ;;
    'rev-parse --verify HEAD') printf '%s\n' reviewed-head ;;
    'merge-base reviewed-head default-tip')
      [[ ${REVIEW_TEST_SCOPE:-} != unrelated ]] || return 1
      printf '%s\n' merge-base
      ;;
    'rev-parse --is-shallow-repository')
      if [[ ${REVIEW_TEST_SCOPE:-} == shallow ]]; then printf '%s\n' true
      else printf '%s\n' false
      fi
      ;;
    'rev-list --max-parents=0 default-tip')
      printf '%s\n' first-commit
      if [[ ${REVIEW_TEST_SCOPE:-} == multiple-roots ]]; then printf '%s\n' another-root; fi
      ;;
    *) return 1 ;;
  esac
}

exec() {
  [[ $1 == codex ]] || fail 'review did not launch Codex'
  shift
  [[ $PWD == "$REVIEW_TEST_ROOT" ]] || fail 'review ran outside the selected checkout'
  printf 'CODEX LAUNCHED\n'
  printf '%s\n' "$@"
  return "${REVIEW_TEST_CODEX_EXIT:-0}"
}

expect_failure() {
  local scenario=$1 message=$2 output status
  shift 2
  if output=$(REVIEW_TEST_SCOPE=$scenario bash "$runner" "$@" 2>&1); then
    fail "unexpected success: $scenario"
  else
    status=$?
  fi
  [[ $status == 2 && $output == *"$message"* && $output != *'CODEX LAUNCHED'* ]] ||
    fail "unexpected failure for $scenario: $output"
}

export -f git exec fail

normal=$(bash "$runner" --base main --output-last-message 'review result.json' 2>&1)
[[ $normal == *'scope=normal default_branch=main default_tip=default-tip comparison=merge-base'* ]] ||
  fail 'normal review did not use the merge base with the resolved branch'
for setting in $'\nexec\n' 'model=gpt-6-sol' $'\nmodel_reasoning_effort=high\n' \
  $'\n--enable\ncli_daybreak\n' 'daybreak=true' 'model_instructions_file=' \
  'references/upstream-codex/rubric.md' $'\n--sandbox\nworkspace-write\n' \
  $'\n--output-last-message\nreview result.json\n' 'git diff merge-base --' \
  'Remove the temporary files and scratch directories you create for the review'; do
  [[ $normal == *"$setting"* ]] || fail "missing review argument or prompt text: $setting"
done

scratch=$(bash "$runner" --base main --from-scratch 2>&1)
[[ $scratch == *'scope=from-scratch default_branch=main default_tip=default-tip comparison=first-commit'* &&
  $scratch == *'git diff first-commit --'* ]] || fail 'from-scratch review chose the wrong root'

expect_failure missing-base 'pass the resolved default branch'
expect_failure missing-ref 'has no local commit: trunk' --base trunk
expect_failure unrelated 'have no merge base' --base main
expect_failure shallow 'requires complete Git history' --base main --from-scratch
expect_failure multiple-roots 'expected one root commit on main' --base main --from-scratch

status=0
REVIEW_TEST_CODEX_EXIT=7 bash "$runner" --base main >/dev/null 2>&1 || status=$?
[[ $status == 7 ]] || fail "expected Codex exit 7, got $status"

printf '%s\n' 'Daybreak review runner checks passed.'
