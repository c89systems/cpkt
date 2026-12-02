# Declared public interfaces

Apply only when product/API work is authorized. Pipeline changes preserve product
interfaces; the skill is not permission to add a library, restyle handles or
introduce a dependency.

Choose a minimal coherent API with clear ownership, lifetimes, errors and naming.
Document public declarations and provide executable usage examples. Public headers
stand alone under the selected C standard and promised C++ compatibility; private
headers/types stay private. Honor allocator and error cleanup contracts.

For C89 Systems APIs, provide a public free function for every public operation.
Recommend a receiver shell for caller-created handles, including a policy object
whose only instance operation is `close(self)`. A constructor and its matching
teardown are a complete caller workflow.

For library-provided handles, recommend a shell when the handle has a coherent set
of operations of its own or when callers operate on it directly within a workflow
that already uses receiver shells. Borrowed responses and callback-scoped editors
can qualify. Library-provided handles that callers only pass as arguments can stay
opaque. Keep implementation state private.

Provide a public constructor for objects callers create. Use a typed configuration
struct or another idiomatic mechanism when callers have meaningful setup choices.
Expose library-provided objects through an accessor or callback as appropriate, and
document ownership and lifetime.
For each shell, mirror every public operation for which its handle is the natural
receiver, including queries and any teardown callers can perform. Give each function
pointer a typed `self` as its first argument. When extending a receiver-shell
workflow, add each new operation with a natural `self` as both a free function and
a member of the appropriate shell in the same change. This includes operations on
related handles that callers use alongside the main receiver. Constructors,
process-wide operations and operations on peer handles without a natural receiver
stay free functions.

Use one implementation for both call forms. Bind the member directly to the free
function when signatures match and use a thin adapter when needed. Document the
shared ownership, lifetime and error contracts. Verify both call forms, including
using them on the same handle within its documented lifetime.

Exposed layout, method pointers, symbols and callbacks are public ABI where shipped.
Follow maturity and external-support policy for source changes. A required
shared-library ABI bump comes from the latest released ABI and advances exactly
one, independently of repository version or pre-1.0 status. No automatic
compatibility shims or format version bump without a support/coexistence requirement.

Enforce public shared-library exports and public-only facade imports with native
visibility/linker facilities. Test the actual linked and extracted SDK, including
a private-symbol negative consumer when meaningful. Header absence is not export policy.

Declared lonejson/format dependencies own product behavior under
[dependency boundaries](dependencies.md). Generators and fixture JSON can use
native/standard facilities. Keep transport, logging and dependency roots below the API.

Streaming means incremental producer-to-consumer flow with bounded internal buffers.
Do not hide full-message materialization, spooling or reconstruction behind that name.
Preserve upstream callback semantics and disclose backend buffering. If a required
backend cannot stream, report the unmet requirement before implementing a workaround.

Machine actions, credentials, environment helpers and live services require explicit
product configuration. Tests cover relevant denied/error paths without exposing secrets.
Language-specific interop belongs to its facade, with public generic borrowed views
only where needed; do not leak runtime/private layouts into an otherwise generic core.
