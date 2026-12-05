---
name: pkt-systems-cmake-lifecycle
description: >-
  Build, test, package and release C/CMake pkt.systems or c89 systems components
  that choose this lifecycle, with or without cpkt. Use simple Make/Bash/CMake/CTest
  workflows; Python is limited to source/data generators and small data fixtures.
metadata:
  short-description: Simple native C/CMake lifecycle
---

# Simple native C/CMake lifecycle

The project spec chooses products, dependencies, supported targets and artifacts.
This skill does not require cpkt, a public library, an SDK or optional services.

## Contract first

Run lifecycle work in the trusted checkout selected by the engineer, with
declared inputs and prepared tools. Creating or using another checkout, clone,
worktree or copied source tree requires explicit engineer authorization, even
under `build/` or in a temporary directory. Keep each authorized checkout's
sources, generated tools, build state and local caches isolated, including when
using environment overrides and symlinks. The project's normal commands may
create owned scratch for declared test fixtures and source archive reconstruction.
Those checks use their declared inputs and configured caches.

One operation owns each mutable workspace. Keep sources, configuration and tool
collections stable during a check. Native dependency tracking assumes ordinary
edits update timestamps. Invalidate affected state explicitly when that
assumption fails. Run commands serially with the project's configured build job
limit.

Use the normal incremental build and test entrypoints by default. Reuse matching
results, local build state and the configured caches. When the project declares
a shared cpkt cache (default `~/.cache/cpkt`), use its verified archives and
prepared tools in place. Keep the shared cache outside checkout-owned cleanup
paths. Never clear or bypass it to force a miss, or seed another cache with
copies, links or mirrors of its entries. Normal extraction and build outputs
use their declared local paths. Cache overrides use owned `build/` or `.cache/`
paths or the declared global cache.

A request to review the lifecycle does not by itself call for a fresh run.
When the task, a declared gate or a diagnosed state problem requires one, use
the project's full `make clean` once in the selected checkout, then run the
normal project entrypoints. Use the full-project cleanup scope even if the
next check is narrower. A gate that performs that full cleanup supplies it.
Do not substitute a new checkout, build directory or empty cache for `make clean`.
Full clean must remove all of `build/`, `dist/` and local `.cache/`, including
hidden entries and generated configuration such as `CMakeCache.txt`. Do not
save or replay settings from that generated state across the clean. The next
run takes its settings from the project's normal inputs. Full clean preserves
the declared global cache and installed workstation prerequisites. Scoped
cleanup removes only the selected owned generated outputs. If cleanup would
remove outputs the engineer asked to preserve, ask before proceeding.

Use `git diff` against the relevant commit or release tag to inspect historical
changes to source, packaging, deployment and local CI. Retaining, copying or
moving old generated outputs aside as comparison baselines requires explicit
engineer authorization. Run declared compatibility checks with their specified
inputs.

The terminal or job runner owns the operation and cancels the whole job/process
group. Helpers run in the foreground and clean owned temporary state on ordinary
failure. Parent-PID-only signalling, hostile process environments and concurrent
in-place mutation are not supported lifecycle interfaces. State a violated
precondition and stop; do not build a supervisor or attestation system around it.

These limits do not waive checks on downloads, declared prerequisites or shipped
bytes. Reject missing required tools, wrong dependency identity, bad checksums,
unsafe cleanup scope and incomplete release evidence.

## Release boundary: no exceptions

For a product release, resolve the project's default branch. It is usually
`trunk`. Use one development branch for implementation, testing and review.
Switch branches in the selected checkout to squash the verified change onto
the local default branch before requesting amendment/signing. Signing, release
tagging and the final release gate use that default-branch commit. Never create
an intermediate release branch or request release signing on the development
branch.

Never push product or pipeline changes to the default branch, or any release tag,
until the final amended commit has a verified signature, its exact local lightweight tag,
and a completed clean release build with all required local tests and
final-artifact checks passing.
The commit is signed; the lightweight tag is not an annotated/signed tag.
Keep remote release refs unchanged throughout preparation, signing and building.
Never push to trigger CI. Hosted builds are optional diagnostics, never release
gates or release artifacts; Darwin release proof uses local osxcross.

Updates limited to documentation or skill instructions follow the project's
verification, commit/signing and explicitly authorized push policy. They create
no release tags or artifacts and do not require a release build.

## Keep implementation small

| Tool | Responsibility |
| --- | --- |
| Make | Public target names, prerequisites and short recipes. |
| Bash | Arguments, environment and readable sequencing. |
| CMake | Configure, dependencies, generation, build and install. |
| CTest | Registered tests, selection, execution and results. |

Use native tool features before adding a script. No competing dependency graphs,
custom schedulers, preset interpreters, receipt services or process brokers.
A helper needs a concrete job that existing tools do not already perform.
Prefer deletion, consolidation or a clearer contract to another mechanism.

Test production behavior and the actual shipped artifacts. Verify changes to
tests, build orchestration, dependency acquisition, toolchains, caches and CI
through the affected normal entrypoints and their results. Do not add tests of
tests or scaffolding, synthetic pipeline fixtures or custom workflow linters.
[Verification](references/local-ci.md)

Recommend CMake Config-mode package version selection for libraries distributed
to downstream CMake consumers. Ship a package version file that reflects the
library's compatibility guarantee.
[Packaging](references/packaging.md#cmake-package-version-compatibility)

Every installed library dependency requirement must specify the minimum
supported version. In pkg-config, use `dependency >= version` in both
`Requires` and `Requires.private`. Use a minimum version in CMake package
configs too. Upper bounds, capped ranges and exact-version requirements are
lifecycle violations. Keep exact build pins in acquisition and provenance.
[Dependency version floors](references/dependencies.md#installed-dependency-version-floors)

Python may implement a CMake-declared source/data generator or prepare/serve small
fixture data. A fixture supplies test inputs; it does not drive the test.
Test execution, assertions and expected-failure checks belong in CTest with
compiled tests or small CMake/Bash tests. Registering a Python test driver with
CTest, or naming it a fixture, does not make it permitted.
Python must not control configure/build/test/install/package/deploy/release decisions.
Any other pipeline Python requires explicit developer permission before writing
or extending it; existing Python and a generic refactor request are not permission.
Porting a large controller into Bash or CMake does not satisfy this rule.

## Thread stack budget

Design for the supported platforms' default worker-thread stacks.
[musl defaults to 128 KiB for newly created threads](https://wiki.musl-libc.org/functional-differences-from-glibc.html#thread-stack-size);
this is distinct from the main thread's stack. glibc commonly provides several MiB,
so passing on glibc can hide stack exhaustion that crashes on musl.

Eliminate large stack allocations, particularly variable-length arrays (VLAs)
and large `alloca()` calls. Prefer heap storage for multi-KiB buffers and aggregates.
Prefer the project's allocator over `alloca()`, even for smaller allocations,
with explicit ownership, allocation-failure handling and cleanup.
A 64 KiB buffer or object always belongs on the heap. Small bounded
chunk buffers of a couple of KiB can stay on the stack when the total budget allows.
Account for the entire active call chain, nested aggregates, recursion, callbacks
and library frames, leaving headroom.

For glibc Debug unit and end-to-end tests, reproduce musl's nominal 128 KiB
default worker stack in the processes under test, including child applications.
Keep main-thread limits and build-tool worker defaults unchanged. With glibc's
default-attribute API, disable the thread-stack cache for test processes
(`GLIBC_TUNABLES=glibc.pthread.stack_cache_size=0`): otherwise a default worker
can reuse a larger cached stack. Verify actual default and nested worker sizes,
preserved explicit stack-size requests, and working guard regions.

Prefer pthread-owned stacks through default attributes or `pthread_attr_setstacksize()`.
Preserve nonzero guards. If using caller-owned memory with `pthread_attr_setstack()`,
provide page-aligned inaccessible guard memory, such as `mprotect(PROT_NONE)`,
outside the usable stack range; pthreads ignores the guard-size attribute in this
case. Verify that guard access faults; mapping permissions alone may not reveal
kernel lightweight guards.

When introducing substantial stack use or fixing stack exhaustion, use a focused
regression on a musl worker thread with default stack settings. Main-thread-only
tests or tests with enlarged thread stacks do not establish this contract.
The constrained glibc run complements native musl verification.

## Editor setup

For projects using clangd, the normal native build must prepare its dependency and
generated headers and publish a compilation database matching editor configuration.
Document that initial build requirement and reuse normal prerequisite inputs
instead of introducing an editor-only SDK or bootstrap. Verify ordinary editor discovery as described in
[operability](references/operability.md) and [local CI](references/local-ci.md).

## Feedback and delivery

Use native build/test logs, manifests, checksums and Git refs as evidence.
Do not create separate narrative reports for successful or failed runs unless
explicitly requested. Keep replies brief and link to existing evidence.

Implement a coherent change and verify it through the affected normal entrypoints
in the selected checkout. Complete the required production and artifact test
coverage. After failure, prove the specific repair with a focused check before
one affected broader rerun.
Build each effective input/configuration once and reuse matching passed checks.
A commit-message change is not a source change; a test edit need not rebuild a library.

Preparation is incremental. Final tagged release starts from clean local generated
state, builds each required configuration once and verifies the final shipped bytes.
Within that run, share equivalent prerequisites and checks. Release failures stop;
repair belongs to a separately authorized iteration. Do not retag, rebuild or
publish inside a failed release.

Review changes under [the simplicity contract](references/review-contract.md).
Use the [shared review stage](../codex-review-and-fix-loop/SKILL.md#review-execution)
when lifecycle work calls for a Codex review. Pass the resolved default branch.
Start with native `codex review` and use the shared `codex exec` fallback when
a cybersecurity notice cancels the review.
A clean review must respect that contract, not merely accumulate safeguards.
Inspect/commit under project policy and state results and remaining work in the
final reply.

Use [Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/):
`type(scope): imperative summary`, with scope optional unless project policy
requires it. Use `feat` for features, `fix` for fixes, and the narrowest appropriate
type for other changes. Mark breaking changes with `!` before the colon or an
uppercase `BREAKING CHANGE:` footer describing the break. Separate the optional
body and footers with blank lines.

Write summaries and bodies to complete, in meaning: "When applying this
commit, it will...". Describe the delivered change; never use commit messages as
review logs, run logs, test reports or release diaries.

## Read only the relevant reference

| Task | Reference |
| --- | --- |
| Commands and ownership | [operability](references/operability.md) |
| Tests and reuse | [local CI](references/local-ci.md) |
| Tool selection and pinned helpers | [toolchains](references/toolchains.md) |
| Dependencies | [acquisition](references/dependencies.md), [reporting](references/dependency-reporting.md) |
| Packaging and release | [packaging](references/packaging.md), [release](references/release.md) |
| Selected/composable packages | [package ownership](references/package-isolation-and-build-reuse.md) |
| Bootstrap/migration | [bootstrap](references/bootstrap.md), [migration](references/migration.md) |
| Declared API/Lua/services | [API](references/api-design.md), [Lua](references/lua.md), [local services](references/podman-kube-e2e.md) |
| Opted-in hosted checks | [GitHub Actions](references/github-actions.md) |
| cpkt-family contracts only | [providers](references/cpkt-providers.md) |
