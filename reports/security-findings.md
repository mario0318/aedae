# Security findings

## T-023 — loopback WebAuthn relying-party experiment

Reviewed: 2026-09-28  
Disposition: APPROVED for the isolated local experiment only; not approved for deployment,
production identity, or the Windows plugin protocol lane.

### Scope and review evidence

- Owner approval covers a narrow browser-mediated WebAuthn experiment on `localhost`.
  The original plugin product and T-019 operation-signing envelope remain paused.
- The pinned dependencies are `@simplewebauthn/server` 14.0.3,
  `@simplewebauthn/browser` 14.0.0, and test-only `playwright-core` 1.63.0
  with an npm lockfile. No custom WebAuthn parser, signer, or private-key store
  was added.
- The peer scope review returned no findings; the implementation review returned
  no critical or high findings. Its four lower-severity observations were
  independently checked against source and resolved as below.
- `npm test`: 5 groups passed, 0 failed. CDP virtual-authenticator tests cover
  registration, authentication, UI button flow, cross-session registration,
  replay, tampered origin/challenge/RP data, wrong credential, and cancel.
  Server tests cover exact host/origin, session cookie, one-use challenges,
  content type, and body bound.
- `npm audit --omit=dev --audit-level=moderate`: zero reported advisories.
- `scripts/build.ps1 -Configuration Debug`: contract verification and guard
  negative tests, native solution build (0 warnings/errors), COM harness,
  VaultStore, ManagementModel, and KeyProtection tests passed. The existing
  foreign-owner fixture reported its known Win32 1307 permission limitation
  while the overall VaultStore suite passed.

### Findings disposition

1. **Medium — cookie omits `Secure`: accepted as documentation.** HTTP
   `localhost` is intentional for this nondeployable demo. The source and README
   now warn not to reuse the cookie policy for an HTTPS deployment. No release
   approval is inferred.
2. **Low — active-session cap denies new sessions: accepted as intentional.**
   The 128-session bound fails closed rather than evicting an active session;
   the behavior is documented.
3. **Info — generic catch conceals internal errors: rejected as a security
   change.** Responses remain generic; the demo does not log verifier exceptions
   that could include challenge or credential details. Debugging may require
   local instrumentation, not production-style request logging.
4. **Info — browser-path skip wording: strengthened.** The browser test now
   fails if Chrome/Edge CDP virtual WebAuthn is unavailable; it cannot silently
   pass through a skip in CI.

### Remaining boundaries

- No real Windows Hello prompt was invoked. A successful virtual authenticator
  is not evidence that Windows Hello works on this machine or in the native
  plugin path. The owner may run the manual demo separately if desired.
- Public credential records and session state are process-memory-only. This
  deliberately lacks persistence, account bootstrap/recovery, rate limiting,
  production cookie policy, and deployment architecture; it is not a service
  security approval.
- An RP controls only its own origin. It cannot serve as a selectable provider
  for third-party websites or close T-019/T-015.

## T-014 — 2026-09-28 protected contract-checker candidate (historical)

Reviewed: 2026-09-28 against `origin/main` at `ef173ca`  
Disposition: APPROVE_WITH_REQUIRED_CHANGES for the 2026-09-28 candidate only;
do not treat it as a review of the current candidate or mark T-014 done. This
review does not authorize an agent to edit the four human-only contract paths.
The former hashes are retained in the commit history of
`reports/T-014-current-review-packet-2026-09-28.md`; that packet now records
the current candidate and remaining gate.

### Required finding

**Medium — source scan can fail open on file-read errors.**
`scripts/ContractCheck.psm1` calls `Select-String` with
`-ErrorAction SilentlyContinue` for both `EXPERIMENTAL_` and SQLite tokens.
If an enumerated file cannot be read, the scanner treats the suppressed error
as no match and can report a clean contract. A read-only probe against a
nonexistent literal path returned `False` under this setting despite
`$ErrorActionPreference='Stop'`. The build's successful current tests do not
exercise this condition.

Required human-authored protected-path remediation: make each scan failure
terminating (for example, `-ErrorAction Stop`), add a negative fixture with an
unreadable/locked selected source file, and prove both the verifier and the
build wrapper fail closed. Re-freeze all four protected SHA-256 values, rerun
the Debug/Release contract and build gates, and obtain a new independent
review plus human code-owner PR approval. Do not copy the older 2026-09-11
hashes; the three script hashes have changed even though the diff shape is
similar.

Remediation status (checked 2026-11-18): commit `8ddf603` applies the code
change and locked-file negative fixture; the guard test passes. The read-error
finding is remedied in code, while the current protected candidate remains
in review. Its hashes are frozen in the updated packet. The new
`tests/contract-locked-propagation.ps1` proves nonzero exits from the verifier
and build wrapper on a locked selected source file. Independent security review
remains outstanding. The code owner recorded
approval for PR #7 at `18b6074` on 2026-11-18; GitHub rejects a formal
Approve review from the PR author.

### Other review observations

- **Low — SQLite token coverage:** the four literal tokens identify the known
  amalgamation names but are not a general ban on custom `sqlite3_*.h`
  headers or other source naming. Decide whether ADR-002 intends a narrow
  known-distribution check or a broader dependency ban before approving the
  protected scanner; document the choice and add a fixture if broadened.
- **Info — artifact selection:** `build/` and `artifacts/` are scanned only
  for `.map`, `.vcxproj`, `.props`, and `.def`. Confirm that generated or copied
  compilable source cannot bypass the scanner; the `src/` tree is scanned
  recursively.
- **Info — negative-fixture coverage:** the guard tests prohibited tokens in
  `src/`, but not selected `build/` or `artifacts/` paths. Add such a fixture
  during the human-owned amendment if the artifact scan remains a security
  control.

The SDK-version, header-hash, stable IID, and method-order checks were not
weakened by this diff. This is a narrow contract-integrity review only; it
does not resolve T-019's signing envelope, replay, or cancellation questions.

## T-024 — synthetic operation-signature boundary lab

Reviewed: 2026-09-29. Disposition: APPROVED for the isolated lab scope only;
no production verifier, plugin registration, or T-015 design approval.

The code uses only Node built-in cryptography with an ephemeral process-local
keypair and synthetic bytes. No Windows/WebAuthn/Hello/plugin API, vault,
credential, network path, or protected ABI file is touched. Five original
tests established that the model rejects changed encoded bytes but accepts
changed transaction/context fields; a sixth test prevents fixture overrides
from silently replacing the signed bytes. `npm test` passed 6/6, and the
native Debug build including contract guards and local tests passed. The
foreign-owner ACL fixture retained its known Win32 1307 permission limitation.

Independent peer review of the constrained change packet found no scope
violation. Its low-severity override observation was accepted and fixed with
a rejecting guard and test. Its medium suggestion to say an attacker could
redirect/retype a signed blob was rejected as a production claim: this lab
does not prove attacker control of broker fields or broker replay reachability.
The README instead reports only what the synthetic signature covers. The
review's information-level observations agreed that G1/G2/G3 and the
production gate remain open.

Residuals: the sample-observed input is not a normative platform contract;
broker lifetime/freshness and cancellation authentication remain unknown.
This lab is evidence for deciding what additional guarantees are necessary,
not evidence that the system-wide provider is safe to register or launch.

Second independent review, 2026-10-18 (Codex, packet and code supplied
inline, no tool access). Verdict: approve with conditions. It flagged the
DONE status as premature; that is answered by the 2026-09-29 approval above,
which it had not been shown. It flagged the five-versus-six test count; that
is the override guard test described above. It correctly noted that RSA key
generation makes the fixtures random, so "deterministic tests" overstated the
acceptance wording; the T-024 entry now says the tests use freshly generated
keys. No security defect or scope violation was found.

## PR #8 — security review at `00847b4`

Reviewed: 2026-12-22 (Claude), full diff against base `46c20ef` (28 files).  
Disposition: no critical, high or medium findings. APPROVE_WITH_CONDITIONS for the
isolated T-023/T-024 experiments only. This does not approve deployment, T-014,
T-015 or T-019.

**Independence limit:** the reviewer also wrote the ceremony-generation fix in
`00847b4`. Its review here is a self-review; someone else must review that commit.

### Findings

1. **Low — challenge expiry is checked only when verification starts.**
   Affected: `experiments/hello-rp/server.mjs`, `consumePending` and `ceremonyIsValid`.
   Condition: a client holding the session starts a verify request within the
   two-minute limit and finishes sending its body later. With the clock advanced four
   minutes, registration returned `200 verified: true`. Node's default 300-second
   request timeout bounds the delay. A valid authenticator response is still needed.
   Remediation: keep `expiresAt` on the ceremony and check it in `ceremonyIsValid`.
   Verify: a paused-body test past the limit returns 400 for both verify routes.
2. **Low — another website can disrupt the demo.**
   Affected: `experiments/hello-rp/server.mjs`, `GET /` and `newSession`.
   Condition: `SameSite=Strict` withholds the cookie on cross-site requests, so each
   one creates a session. In Chromium, a cross-site page (served from `127.0.0.1`)
   filled all 128 slots, after which new visitors got 503. A cross-site link also
   replaced the existing session cookie, losing the registration. No data is
   exposed and sign-in is not bypassed. Public-to-loopback browser protections
   were not tested. The earlier review accepted the cap, not this cross-site trigger.
   Remediation: create sessions only when `Sec-Fetch-Site` is `none` or
   `same-origin`, and otherwise serve no session; or document the limit.
   Verify: repeat the cross-site flood and link tests; the session and capacity survive.
3. **Low — the registration algorithm list is not enforced.**
   Affected: `experiments/hello-rp/server.mjs`, `/api/register/verify`.
   Condition: options offer ES256 and RS256, but an EdDSA credential was accepted,
   because `supportedAlgorithmIDs` is not passed to verification and the library
   default applies. EdDSA is not itself weak; the policy just is not enforced.
   Remediation: use one shared list for both calls.
   Verify: an EdDSA registration returns 400.

### Approval gates

- The code-owner approval on PR #8 names `2a05d692a2`. Eight files have changed
  since, including `server.mjs`. The current head needs a new owner approval.
- The T-023 approval above is dated 2026-09-28 and predates `00847b4`.
- PR #8 is stacked on PR #7, whose independent T-014 review is still open.

### Evidence

- No protected contract file, `AGENTS.md`, `.github`, `src/`, `web/` or spec file
  changes. The four protected SHA-256 values match the T-014 packet.
- `npm test`: hello-rp 15/15, signature lab 6/6. `npm audit`: zero advisories.
  All lockfile entries resolve to npmjs with integrity hashes and no install scripts.
- Checked without finding a defect: Host and Origin checks, path handling, one-use and
  session-bound challenges, body limits, aborted requests, response headers, page script,
  the signature lab, and a pattern scan for committed secrets.
- Cancel cannot interleave with options generation in the installed library: 0 of 100
  calls outlived an event-loop turn.
- Not tested: a real Windows Hello device. The native build was not rerun.

### Remediation of the PR #8 findings

Date: 2026-12-22. Status: all three fixed in the working copy; independent review pending.
The author of the fixes also wrote the review above, so this is not an approval.

1. Challenge expiry: `ceremonyIsValid` now also checks `expiresAt`, after the body is
   read and again before state changes. Four tests cover both routes in both phases.
2. Cross-site disruption: `GET /` creates a session only when `Sec-Fetch-Site` is `none`,
   `same-origin` or absent. Absent is allowed because browsers always send the header to
   localhost; a local non-browser process can still fill the 128 slots. A first visit
   through another site's link now shows the page without a session (see the README).
   An HTTP test and a real-browser flood and link test cover it.
3. Algorithm policy: one ES256/RS256 list is used for options and verification. A test
   rejects an EdDSA registration.

Evidence: each new test fails on the `00847b4` server. The hello-rp suite passes 22/22,
including the virtual authenticator flow.

## T-014 — 2026-12-24 review of the current protected files

Reviewer: Claude (AI agent), which did not write the reviewed files.
Disposition: **APPROVE_WITH_REQUIRED_CHANGES**. Findings 1 and 2 are required.
Scope: contract integrity only, for the four hashes in
`T-014-current-review-packet-2026-09-28.md`. COM lifetime was not re-reviewed.

The packet's hashes are for CRLF checkouts. An LF checkout gives different values; converting the
files to CRLF reproduces all four, so this review covers the exact candidate.

The `8ddf603` fix works: an unreadable source file stops the scan. This is now also tested on hosted
Windows by `tests/source-policy.ps1`. No finding below is present in the repository today; each is a
change that the guard would fail to stop.

1. **MEDIUM: the SDK pin can be bypassed in a project file.**
   Affected: `Invoke-AeDaeProjectSdkCheck` in `scripts/ContractCheck.psm1`.
   Condition: the check is a text match for one exact tag. It accepts an additional
   `WindowsTargetPlatformVersion` with a `Condition`, a pin inside a comment, a `WindowsSdkDir`
   override, an extra import, or a parent `Directory.Build.props`. The compiler can then use headers
   other than the ones hashed. The project files are not in `CODEOWNERS`.
   Remediation: parse the XML and refuse redirects, as in the proposal.
   Verify: each case is rejected and the three real projects still pass.
2. **MEDIUM: the source scan skips files that can be compiled.**
   Affected: `Invoke-AeDaeSourceCheck`.
   Condition: a prohibited name in a `.cpp`, `.h` or `.targets` file under `build/`, anything under
   `tests/`, a root-level MSBuild file or a hidden file is not reported.
   Remediation: widen the file selection, as in the proposal.
   Verify: each location is rejected and the clean repository still passes.
3. **LOW: a missing `src/` directory passes the scan.**
   Remediation: throw when it is absent.
   Verify: a root without `src/` is rejected.
4. **LOW: text matching cannot see assembled names.**
   Condition: token pasting, split string literals, line splices, or UTF-16 without a byte-order mark.
   Remediation: accept as a limit, since the guard targets accidental use, or also search the built
   binaries for the names.
   Verify: a split-string fixture is found in the binary.

Proposal and test evidence: `T-014-contract-guard-proposal-2026-12-24.md`.

## T-017 — 2026-12-24 branch protection is weaker than recorded

Severity: **HIGH** for governance. No unauthorized change was found.

`T-017-governance-evidence.md` records one required approval and last-push approval on `main`.
The live settings on 2026-12-24 are `required_approving_review_count: 0` and
`require_last_push_approval: false`. The other recorded settings are unchanged.

Exploit condition: T-017 found that with zero required approvals, an owner-authored change to a
protected path reported `CLEAN`. Agents push with the owner's identity, so GitHub may no longer
block an agent-authored pull request that edits the contract files.
Remediation (human owner): restore both settings, or record that the weaker rule is accepted.
Verify: re-read the protection settings and repeat the PR #2 rejection probe.
No setting was changed and no probe was run in this review.
