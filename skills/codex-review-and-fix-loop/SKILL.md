---
name: codex-review-and-fix-loop
description: Start a Codex goal to repeatedly run a prescribed review against a repository's default branch, commit and fix actionable findings, and stop only at a clean review or a developer decision boundary. Use when a developer asks to review and remediate a branch or working tree.
license: MIT
metadata:
  author: shared
  version: "0.1"
---

# Objective

Turn a Codex review into a safe, evidence-backed remediation goal. Each complete remediation batch is validated and committed with a Conventional Commit before the next review. Continue until the reviewer reports no unresolved issues, unless an architecture/API decision requires the developer to choose a direction.

# Activation Cues

Use this skill when the developer asks to:

- run a Codex review and fix its findings;
- review a branch or working tree against the default branch;
- address actionable review comments while preserving repository invariants;
- re-review a change after fixing review findings.
- explicitly request a whole-codebase review from the first commit on the default branch.

Do not use this skill for an architecture redesign, an API migration, or a performance-optimization project that is not prompted by a review finding.

# Inputs and Outputs

Inputs:

- A Git work tree and the repository's intended default branch.
- The `codex` CLI authenticated and available on `PATH`.
- Repository quality gates and, when applicable, its performance gate.
- Developer direction for any required architecture, refactoring, or public-API decision.

Optional review scope:

- **From-scratch whole-codebase review:** activate only when the developer explicitly asks to review the entire codebase from the first commit on the default branch. Do not infer this scope from an ordinary request to review a branch, run a thorough review, or fix findings.

Outputs:

- Fixes for actionable, in-scope findings, with project invariants preserved.
- Updated tests and affected documentation, public-API comments, and facade implementations.
- A recorded, scoped exception for each intentional out-of-scope finding.
- One or more Conventional Commits containing only the remediation batches owned by this loop.
- A clean final review or a clearly reported developer decision boundary, plus a closeout report listing commits, findings, review scope and baseline, every validation command run, and pre-existing/concurrent working-tree changes.

# Preconditions and Scope

1. Read repository instructions and identify the branch under review. Determine the canonical default-branch name from `refs/remotes/origin/HEAD`, removing the `origin/` prefix; if unavailable, use the repository's documented default, then a local `main` or `master` fallback. The result must be a branch name such as `main`, `trunk`, or `master`. If it remains ambiguous, ask the developer before running the review. Require a matching local branch at `refs/heads/<default-branch>`; if it is absent, pause and ask the developer rather than fetching or substituting a remote-tracking ref. Record the local branch's commit as the expected default-branch tip.
2. Determine the checked-out branch with `git symbolic-ref --quiet --short HEAD` and record it as the topic branch for this loop. Record `git rev-parse HEAD` as the expected `HEAD` commit. A non-zero symbolic-ref result means `HEAD` is detached: stop dependent review work and ask the developer to check out or name the intended topic branch. If `HEAD` is on the resolved default branch, also stop dependent review work and ask the developer to switch to or name the intended topic branch. For normal branch-review scope, require `git merge-base <expected-default-branch-tip> <expected-HEAD>` to return a merge base. If it does not, pause and ask for the intended baseline rather than reviewing unrelated histories. Do not require the current default-branch tip to be an ancestor: a valid topic branch can predate newer default-branch commits. Do not run review or create remediation commits while `HEAD` is detached or on the default branch unless the developer explicitly directs it.
3. Capture a preflight snapshot with `git status --porcelain=v1 -uall`, recording pre-existing staged paths separately, and inspect the diff against the default branch. Establish and track which files the loop owns before editing. Preserve pre-existing or unrelated working-tree changes; do not stage them. If an owned fix overlaps another developer's uncommitted or staged work, ask before staging or committing that file.
4. Discover the relevant build, test, lint, documentation, supported-platform, and performance instructions from repository documentation and CI configuration. Read any existing review-exception records before triage.
5. Invocation authorizes local commits for remediation batches created by this loop. Do not push, open a pull request, alter CI configuration, rewrite history, or change supported-platform policy unless the developer explicitly asks.

# Goal Lifecycle

Before the first review, start Codex Goal mode when the current Codex client/session supports it. In an interactive Codex CLI session, use `/goal`; use the equivalent goal mechanism in other Codex clients. Set one goal for this repository and branch with this completion contract:

```text
Review and remediate this topic branch in the selected review scope. Follow the native review and codex exec fallback rules in Review Execution. Use default-branch scope unless a from-scratch whole-codebase review was explicitly requested. Fix every reported issue that is actionable and in scope, run all applicable validation and performance gates, and commit each completed remediation batch with a specific Conventional Commit before the next review round. Finish only when the selected review reports no issues. Stop dependent work and request direction if HEAD is detached, on the default branch, or no longer equals the expected commit; if the default-branch tip changes; before an architecture, public-API, compatibility, data-format, or supported-platform decision; when a documented exception recurs unchanged after re-review; or when a non-actionable finding cannot be resolved by an in-scope remediation commit.
```

Do not replace an active unrelated goal. If the active goal already includes this review, run the loop within that goal instead of creating another one. A clean review completes only the review stage; mark a broader goal complete only when its entire objective is achieved. Keep the goal in the same session while the loop runs. At a developer decision boundary, request the required direction and stop dependent work; keep the goal active while input is pending. Set the goal to paused only at the developer's explicit request, and apply the client's blocked-status rule when a blocker persists. Goal mode does not grant broader access or change approval requirements.

If Goal mode is not available in the client/session, run this same procedure as a normal task. Its absence is not a blocker and must not weaken the completion contract.

# Review Execution

## Native review

Start each round with native `codex review` using `gpt-6.2-sol` and `high` reasoning, unless the current goal has switched to the fallback below. Run from the selected repository. In default-branch scope, pass the resolved local branch name, such as `trunk`, to `--base` and omit the positional prompt.

```sh
native_review_log="$(mktemp "${TMPDIR:-/tmp}/codex-review.XXXXXX.log")" || exit $?
printf 'Native review log %s\n' "$native_review_log"
if codex review -c model=gpt-6.2-sol -c model_reasoning_effort=high \
  --base "$default_branch" >"$native_review_log" 2>&1; then
  review_exit=0
else
  review_exit=$?
fi
```

For an explicitly requested from-scratch review, require full history and exactly one root commit on the local default branch. Omit `--base` and use the positional prompt `changes against <root-commit>` with the same model and reasoning flags. If the required baseline cannot be resolved, report the error and ask for direction before continuing.

## Codex exec fallback

Retry the same round once using the [fallback review script](scripts/daybreak-review.sh) when the native review was cancelled and the CLI or service explicitly attributes the cancellation to a cybersecurity notice. Recheck the recorded scope and commits before retrying. An ordinary review finding about security, an exit code, an ambiguous interruption, or a notice accompanying a complete reviewer result does not trigger a retry.

Track the streak across rounds and continuations of the current review-and-fix goal, or within this loop invocation if Goal mode is unavailable. Start at zero. A qualifying native cancellation increments the streak. Any other native outcome resets it. Fallback results leave it intact. After the first cancellation and its fallback, start the next round with native review. After the second consecutive cancellation, use the fallback for that round and all remaining rounds. A standalone lifecycle review starts native and applies the same one-retry rule.

The fallback runs `codex exec` with `gpt-6-sol`, `high` reasoning, and the Daybreak Blue access mode enabled. Its workspace-write sandbox allows shell network access for normal build and test commands. It loads the [native Codex review rubric](references/upstream-codex/rubric.md) from OpenAI Codex revision `460c589244808f6be679cffa15570af94b8c35df`. See the accompanying [Apache 2.0 license](references/upstream-codex/LICENSE) and [notice](references/upstream-codex/NOTICE).

Set `$review_runner` to the absolute path of the script beside this skill. Use a fresh log for the fallback and retain the cancelled native log as evidence. Pass `--from-scratch` along with `--base` when retrying that scope.

```sh
fallback_review_log="$(mktemp "${TMPDIR:-/tmp}/codex-exec-review.XXXXXX.log")" || exit $?
review_result="$fallback_review_log.result.json"
printf 'Fallback review log %s\nFallback review result %s\n' \
  "$fallback_review_log" "$review_result"
if bash "$review_runner" --base "$default_branch" \
  --output-last-message "$review_result" >"$fallback_review_log" 2>&1; then
  review_exit=0
else
  review_exit=$?
fi
```

## Review results

Use the coding harness's managed terminal session with PTY allocation disabled. Launch one attempt at a time and follow that session through completion, waiting in intervals of at most 60 seconds. Record the temporary file paths printed by each attempt so you can read and remove them after its terminal session exits.

Triage a complete reviewer report even when the command exits nonzero. Handle incomplete results and execution, authentication, or baseline errors as tool failures unless a native cancellation qualifies for the fallback. If the fallback fails to produce a complete result, report the failure under the ordinary abort rules.

Record the reviewer used, scope, default branch and tip, and comparison commit. Preserve the cancellation evidence when using the fallback.

## Review cleanup

Each reviewer removes the temporary files and scratch directories it creates for the review. Use cleanup traps for scripts that create scratch. After the reviewer exits, remove any review-owned scratch it left behind, including after failure or cancellation. Preserve pre-existing files and reusable outputs from normal project build and test commands.

The caller owns the temporary review logs and fallback result file. Read and triage them, record the findings or cancellation and the relevant diagnostics, then delete the exact recorded paths before starting another round or ending the task. This also applies after failure or cancellation. For example, with the paths from the review attempts in this round:

```sh
for review_file in "${native_review_log:-}" "${fallback_review_log:-}" "${review_result:-}"; do
  if [ -n "$review_file" ] && [ -f "$review_file" ]; then
    unlink "$review_file" || exit $?
  fi
done
```

# Procedure

1. Immediately before every review attempt, confirm `HEAD` is attached to the recorded topic branch, is not on the default branch, and that `git rev-parse HEAD` equals the expected `HEAD` commit. Also confirm the local default branch matches its recorded tip. If either commit differs, another process may have changed the review scope: stop dependent review work and ask the developer how to proceed. Follow [Review Execution](#review-execution) from the repository root for the resolved default branch and selected scope. If the CLI, authentication, or required branch information is unavailable, report the blocker and the command/error.

2. Triage each finding against the code, tests, repository invariants, and declared support policy. Treat a finding as actionable only when there is evidence of a defect, security issue, correctness/reliability risk, broken contract, or other behavior the project intends to support. Do not make speculative, stylistic, or unnecessary changes merely to satisfy the reviewer. For a non-actionable finding that is not an intentional out-of-scope behavior eligible for step 5, preserve the triage evidence and stop dependent review work and request developer direction. Do not re-run review without a remediation commit merely to see whether the same report recurs.

3. For each actionable in-scope finding:

   - Make the smallest coherent fix that preserves established invariants and compatibility.
   - Cover regressions in production behavior or shipped artifacts with focused tests. Verify repairs to tests, build and dependency plumbing, or CI by running the affected normal command and inspecting its results.
   - Keep affected documentation, public API comments, examples, and facade/adapter implementations consistent with the changed behavior. Inspect both the implementation and every public or facade surface that represents it.
   - Run the focused validation for the changed area before broad gates.

4. Stop before implementing a finding when resolving it would require any of the following:

   - an architecture change or substantial refactor;
   - a public API, compatibility, data-format, or supported-platform policy change;
   - a trade-off among materially different correct implementations.

   Explain the finding, evidence, affected invariants, and realistic options to the developer. Recommend the approach that best serves the repository's stated intent and invariants when it is materially better. Do not implement a workaround solely to preserve the current shape unless the developer chooses that direction.

5. Handle intentional out-of-scope findings as exceptions, not as fixes. Verify the behavior is genuinely intentional and that the finding does not affect a declared platform, contract, or release target. Record a concise, discoverable exception in the project's existing review/policy/support documentation; if none exists, create `docs/review-exceptions.md`. Include the finding, affected scope, rationale, owner or policy source when known, and the condition that would require reconsideration. Future invocations must search for and read these exceptions during preflight.

   Commit the exception as its remediation batch and re-run review once. If that re-review reports the same exception with materially the same affected scope and rationale, do not edit code or documentation merely to force a different result. This is a decision boundary: stop dependent review work, report both review outputs and the exception record, and ask the developer whether to change the policy, accept a different implementation, or adjust the review guidance.

6. Assess performance before and after each change that can affect a known hot path, such as an inner loop, allocation-heavy path, serialization/deserialization path, high-frequency request path, query path, or startup-critical path. If the build or CI system defines a relevant performance gate, run it unless the developer specifically declines performance execution. For a repeatable local gate, collect a comparable pre-change baseline when practical.

   - If the gate regresses, investigate the measured cause and reclaim the lost performance before closeout.
   - When a code smell in the hot path causes avoidable work, optimize the hot path itself: reduce repeated work, allocations, indirection, synchronization, I/O, or algorithmic cost as evidence supports.
   - Do not present caching as the default performance remedy. Use caching only when it demonstrably addresses the measured cause and its invalidation, memory, and correctness costs fit repository invariants.
   - If no relevant performance gate exists, state that fact and run the strongest available focused correctness gate; do not invent a benchmark or claim performance was validated.

7. Run the repository's required quality gates relevant to the change. Use targeted production or artifact tests and the affected normal build, test, lint, or documentation entrypoints. Treat a failure as a blocker unless it is demonstrably pre-existing; record evidence for any pre-existing failure.

8. Commit the completed remediation batch before another review can run:

   - Confirm `HEAD` is still attached to the recorded topic branch and that `git rev-parse HEAD` still equals the expected `HEAD` commit. If either changed, stop dependent review work; do not commit on the new branch or atop an unknown commit.
   - Inspect the staged diff and stage only files owned by the batch; never use a blanket stage operation that could include unrelated work.
   - If unrelated paths were already staged at preflight or have been staged concurrently, preserve their index state. Do not use a plain `git commit`, which would include them. Commit only the loop-owned paths with `git commit --only -- <owned-paths>` and the selected Conventional Commit message. If the batch cannot be represented safely by explicit paths, pause for developer direction.
   - Run `git diff --check --cached -- <owned-paths>` and `git diff --check -- <owned-paths>`, then review the staged diff for the owned paths before committing. Do not let unrelated pre-existing changes determine this batch's result. For every owned path, also verify that `git diff -- <owned-paths>` is empty, so the working tree still matches the reviewed index. If it does not, re-triage and validate the changed content before staging; do not let `git commit --only -- <owned-paths>` commit an unreviewed working-tree update.
   - Create a Conventional Commit subject that accurately describes the batch, such as `fix(parser): reject truncated frames` or `docs(platform): record Windows support exception`. Use an appropriate Conventional Commit type and an optional concise scope. Do not use a generic message such as `fix review findings`.
   - Include a commit body when it helps identify the reviewer finding, invariant, compatibility decision, or validation evidence.
   - After a path-limited commit, compare the current index with the preflight staged-path record. Confirm unrelated staged paths remain staged and unaltered; report any concurrent difference without staging or committing it.
   - Only after the loop-owned commit succeeds, update the expected `HEAD` commit with `git rev-parse HEAD`.
   - Before another review, capture `git status --porcelain=v1 -uall` and reconcile it with the preflight snapshot and loop-owned file list. If a hook or tool left a loop-owned staged or unstaged change, validate it as a new remediation batch and commit it before reviewing again. Preserve clearly unrelated pre-existing changes. If a new change is concurrent, overlaps another developer's work, or its ownership is unclear, stop dependent review work rather than reviewing it.
   - If Git refuses the commit, the staged scope is unclear, or validation is failing, stop and resolve the blocker; do not re-run review against uncommitted loop changes.

9. Start the next review round only after the remediation batch commit succeeds. The fallback after a confirmed cybersecurity cancellation belongs to the same round. Repeat triage, fix, validation, performance assessment, documentation synchronization, and commit steps for every reported issue. Finish only when the reviewer reports no issues. Apply the recurring-exception guard in step 5. At an architecture/API decision boundary, stop dependent review work and request developer direction.

10. After a clean review and before completing the goal, run `git status --porcelain=v1 -uall` again and reconcile it with the preflight snapshot and the loop-owned file list:

   - A loop-owned file with staged or unstaged changes blocks completion. Validate and commit it as the appropriate remediation batch, then return to step 9 and run the selected review scope again. Pause for developer direction instead if its scope is unclear.
   - Preserve every pre-existing or concurrent unrelated change. Do not stage it. List it separately in closeout so it is not mistaken for loop output.
   - Do not claim a clean working tree when unrelated changes remain; claim only that no loop-owned changes remain uncommitted.

# Failure Modes and Abort Conditions

- Default branch cannot be determined or has no matching local branch: ask the developer; do not guess, fetch, substitute a SHA, or pass a remote-tracking ref to `--base`.
- `HEAD` is detached: stop dependent review work and ask the developer for the intended topic branch. Do not review or commit until directed.
- `HEAD` is on the default branch: stop dependent review work and ask the developer for the intended topic branch. Do not review or commit until directed.
- The checked-out branch changed from the recorded topic branch: stop dependent review work and ask the developer whether to resume on the original branch or adopt the new branch. Do not review or commit until directed.
- `HEAD` no longer equals the expected commit: stop dependent review work and report the expected and observed commits. Another process may have committed, rebased, or reset the topic branch; do not review or commit until the developer decides whether to adopt that history.
- The default-branch tip no longer equals the recorded commit: stop dependent review work, report the expected and observed commits, and ask whether to restart against the new baseline.
- The recorded default-branch tip and expected topic `HEAD` have no merge base in normal scope: pause and ask for the intended baseline.
- From-scratch scope is requested in a shallow repository, the default branch is unavailable locally, or it has multiple root commits: pause and ask the developer for the intended baseline. Do not infer or fetch one automatically.
- After applying the review execution and fallback rules, an attempt fails to run or yields an incomplete reviewer result: report the exact failure and preserve the work tree.
- Finding conflicts with a documented invariant or policy: verify the policy and record/maintain an exception rather than violating it.
- A finding is non-actionable but is not an intentional out-of-scope behavior eligible for an exception: stop dependent review work with the triage evidence and request developer direction. Do not re-run review without a remediation commit.
- A committed exception is reported again with materially unchanged scope after one re-review: stop dependent review work and request a developer decision; do not continue the review loop automatically.
- Required architecture/API decision: stop dependent review work at the decision boundary and request developer direction with a recommendation. Do not resume it automatically.
- Quality or performance gate fails: do not declare the loop complete until the regression is fixed, the failure is shown to pre-date the work, or the developer accepts a documented exception.
- A remediation batch cannot be committed: do not re-run review; report the staging, validation, identity, hook, or Git error that prevents the required commit boundary.
- An owned path differs between the reviewed index and working tree immediately before commit: re-triage and validate it before staging, or pause if its ownership is unclear. Do not commit unreviewed working-tree content with `git commit --only`.
- Unrelated staged paths would be included in a remediation commit or the batch cannot be committed safely with explicit paths: preserve the index and pause for developer direction.
- Post-commit reconciliation finds a new change with unclear ownership or overlapping concurrent work: preserve it and stop dependent review work. Do not start another review that could incorporate it.
- Final working-tree reconciliation finds loop-owned staged or unstaged changes: do not complete the goal until they are committed and followed by another clean review, or the developer directs otherwise.
- No findings: no commit is needed; report the clean review and validations performed.

# Safety and Side Effects

- This skill reads repository history and configuration, runs local review/build/test commands, edits source/tests/documentation, and creates local Git commits for its own completed remediation batches.
- Edits and commits are non-idempotent; make only scoped, review-driven changes and preserve unrelated work. Do not amend, squash, reset, or otherwise rewrite existing commits.
- Network access, credentials, the `codex` CLI, and CI permissions are not assumed. Request the necessary authorization before using a remote or privileged performance/CI gate.
- File removal is limited to loop-owned remediation and cleanup explicitly required by this procedure. Preserve unrelated files; this skill alone does not authorize resetting Git state, rewriting history or publishing changes.

# Verification

Completion requires all applicable conditions below:

1. Every round followed the native review and `codex exec` fallback rules through managed terminal sessions. Completed rounds have a complete reviewer report. Review-owned temporary files were removed after triage. Closeout records the reviewer, scope, default branch and tip, comparison commit, and any qualifying cancellations.
2. The final review in the selected scope reports no issues, unless work is paused at an architecture/API, non-actionable-finding, or recurring-exception decision boundary and the developer has been given a concrete recommendation.
3. Every remediation batch, including loop-owned hook or tool output found after a commit, is validated and committed before the next review with a specific Conventional Commit message. The reviewed index matched the owned working-tree paths at commit time. No unrelated staged path was included or altered; path-limited commits were used when necessary.
4. Each fix has proportionate focused validation; required broader quality gates pass, or pre-existing failures are evidenced and reported.
5. Changed behavior agrees across implementation, tests, documentation, public API comments, and facades/adapters.
6. Every hot-path-affecting change has passed the relevant performance gate unless the developer declined it; any measured regression is resolved or explicitly accepted by the developer.
7. Intentional exceptions are discoverable, scoped, committed, and available to the next review.
8. Final working-tree reconciliation confirms no loop-owned change remains staged or unstaged; any reconciliation commit was followed by another clean review. Pre-existing or concurrent unrelated changes are preserved and reported separately.
9. Every review and remediation commit ran from the recorded attached topic branch at the expected `HEAD` commit, against the recorded default-branch tip, unless the developer explicitly authorized a different branch state. The expected topic-branch commit advanced only after a successful loop-owned remediation commit.
