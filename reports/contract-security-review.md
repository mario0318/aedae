# T-014 Contract security review

Reviewed: 2026-08-27  
Status: T-014 scope closed 2026-12-28 - protocol and registration implementation remain blocked

## 2026-11-18 scope reconciliation

This document records the 2026-08-27 review. The two HIGH findings below are
assigned to T-015 (request signatures) and T-016 (transaction lifecycle), not
to the narrow T-014 completion criteria. T-014 now covers the pinned contract
integrity and bootstrap COM lifetime only; see `tasks.md`. Its current four
protected-file hashes are in `T-014-current-review-packet-2026-09-28.md`.
The source scanner's read-error fix and locked-file fixture landed in
`8ddf603`. The code owner recorded approval on PR #7 at `18b6074`.
`tests/contract-locked-propagation.ps1` proves the verifier and build wrapper
exit 1 on a selected locked source file. An independent security review of the
exact protected files remains open. None of this resumes
T-015, T-016, T-019, provider registration, or real credential operations.

## 2026-12-28 guard review complete, T-014 closed

The review of the exact protected files is done. The merged fix is PR #20 (`049cd6b`). `tasks.md` lists
the reviewed hashes, the evidence and the known gaps. The pinned-ABI and COM unload findings below are no
longer pending review for the bootstrap.

T-014 is closed for the contract integrity and bootstrap COM lifetime scope. Its last condition was T-017,
which the owner closed on 2026-12-28 by accepting the current settings on `main`. GitHub requires a pull
request and passing checks, but allows a protected change from the owner's account to merge without an
approving review. The two HIGH findings stay open under T-015 and T-016.

## Contract baseline

- Reviewed SDK: `10.0.26100.0`.
- Reviewed headers: `webauthnplugin.h` SHA-256 `8B8897A5FE7D4575B5DE8287C7F0E79CED3D96CAF6D273BC7E473E225AC873B8`; `pluginauthenticator.h` SHA-256 `3B5C60E4972AA9FCD3BD6499335F5BE241A757DD628E231FF0AE7ADBC7F859E7`.
- `IPluginAuthenticator` inherits `IUnknown` and requires `MakeCredential`, `GetAssertion`, `CancelOperation`, and `GetLockStatus`.
- The v2 APIs are explicitly named `EXPERIMENTAL_WebAuthNPluginAddAuthenticator2` and `EXPERIMENTAL_WebAuthNPluginPerformUserVerification2`.

Experimental declarations are not approved for product use. A future missing or renamed symbol must stop the build. There is no fallback to an unprefixed or older API without a new contract review.

## Findings

### HIGH - operation request signatures must fail closed before all further processing

The operation request carries a signature and the platform provides an operation-signing public-key API. The Microsoft Passkey Manager sample calculates signature verification status but continues to `PerformUserVerification` without requiring the result to succeed. This must not be adopted.

Required remediation before any registration or protocol task:

1. Retrieve the platform operation-signing key using the official API.
2. Reject absent, malformed, or invalid signatures before decoding CBOR, displaying UI, invoking Hello, touching vault state, selecting a credential, or producing a response.
3. Authenticate cancellation requests under the same rule.
4. Add negative tests that prove no UI, Hello prompt, key access, or response occurs after verification failure.

### HIGH - cancellation and lock state require a concurrency design

The official interface requires `CancelOperation` and `GetLockStatus`; its headers do not supply the project’s transaction-state or threading policy. Before broker activation, define a transaction-bound state machine with an atomic terminal canceled state, no response after cancellation wins, and a conservative locked-on-error status. Cover concurrent cancel, completion, and shutdown in integration tests.

### MEDIUM - the header check is presence-only, not a pinned ABI integrity gate

Remediation implemented, pending security review: the verifier reads `WindowsTargetPlatformVersion` from the actual `AeDaePlugin.vcxproj` build input and requires the approved `10.0.26100.0` version before locating and hashing the headers. It compares all three approved header hashes, verifies the stable interface IID and method order, and rejects unprefixed v2 declarations. `WebAuthnContractAssertions.cpp` adds x64 compile-time assertions for selected stable registration structure sizes and offsets. The guard’s negative tests prove failure for a mismatched project SDK version and a deliberately mutated header copy. Future SDK re-pinning requires a new security review.

### MEDIUM - v2 experimental APIs carry ABI and buffer-binding risk

The v2 declarations change CLSID and transaction-ID pointer conventions. Its user-verification request additionally accepts a caller-provided buffer to sign without hashing. Do not use v2 until an explicit architecture and security decision defines algorithm, exact data binding, buffer lifetime, downgrade behavior, and supported Windows build policy.

### MEDIUM - COM unload accounting is incomplete

Remediation implemented for the bootstrap, pending security review: module-level live-object and server-lock accounting make `DllCanUnloadNow` return `S_FALSE` while a class factory, authenticator instance, or server lock is retained. The activation harness separately verifies factory/instance transitions and that a server lock alone keeps the DLL non-unloadable after its originating factory is released. This review covers bootstrap COM object and server-lock accounting only. Transaction, cancellation, completion, destruction, callback, and operation-lifetime races remain unimplemented and exclusively deferred to T-016.

## Required security invariants for the next implementation task

- Every assertion requires fresh successful Windows Hello verification. Cancellation, timeout, ambiguity, or failure yields no signature or response.
- Private keys remain local-only and protected at rest as required by `security.md`; this review approves no temporary plaintext-key exception.
- RP ID validation, request authentication, and operation cancellation all fail closed.
- Logs contain neither credential data, challenges, signatures, raw key material, nor unnecessary identifiers.

## Evidence reviewed

- `security.md`, `functional.md`, `architecture.md`, and the bootstrap sources.
- Windows SDK `webauthnplugin.h` and `pluginauthenticator.h` at the locked paths in `reports/webauthnplugin-contract.md`.
- Microsoft Passkey Manager sample registration and authenticator implementation, especially the request-signature, user-verification, cancellation, and lock-state paths.

## Disposition

T-014 remains `IN_REVIEW` pending the narrow gates above. The request-signature
and transaction-lifecycle findings remain open under T-015/T-016 and continue
to block protocol and provider-registration work. The bootstrap contract and
COM-lifetime remediations do not authorize T-004, `MakeCredential`, or
`GetAssertion`.
