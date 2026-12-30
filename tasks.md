# Windows Personal Authenticator – Task Backlog

Last restructured: 2026-08-29 (see `reports/ADR-001-experimental-v2-apis.md`)

## Operating rules

- Every task must be small, testable, and associated with exact files or modules.
- Agents update only files within their authorized ownership boundary.
- No code task is complete without a build/test result or an explicit explanation of why the
  result cannot run.
- Security-sensitive tasks require Security review before merge.

## Status values

`TODO` | `IN_PROGRESS` | `BLOCKED` | `PAUSED` | `IN_REVIEW` | `DONE`

`BLOCKED` means waiting on another task in this backlog. `PAUSED` means waiting on something
outside this project's control.

## Lane structure

This backlog has two independent lanes. Blockage in one does not imply blockage in the other.

**Protocol lane — still PAUSED on the external dependency, but the question is now precise.** The
pinned public headers do not define the operation-signing envelope. As of 2026-09-08 a *candidate*
construction is identified from the `PasskeyManager` sample — signature over the encoded request
bytes, SHA-256, key-blob-driven padding — but sample behaviour is not a contract, and T-015 requires
an exact contract-defined byte sequence. See
`reports/T-019-operation-signing-envelope-finding.md`. T-015 remains blocked until Microsoft
confirms or rejects the construction. The v2 plugin APIs remain not adopted (ADR-001) and appears
unnecessary. **No protocol work is authorized while this lane is paused** — no plugin registration,
request decoding, Windows Hello invocation, credential operation, signing, or v2 invocation. What
changed on 2026-09-08 is only that T-019 is no longer open-ended research: it is one clarification
request with three questions. Preparing that request is documentation progress and does not satisfy
the missing authoritative-evidence requirement.

**Local lane — OPEN.** Vault, key protection, UI, and repository governance are independent of the
envelope question and proceed now against synthetic, non-credential data.

**Separate RP experiment — OPEN, not a plugin implementation.** The owner approved a
loopback-only standard browser WebAuthn proof of concept on 2026-09-28. It is governed
by T-023 below and ADR-003. It cannot satisfy any paused protocol task or count as
a system-wide authenticator launch.

**Separate signature-boundary lab — OPEN, not a plugin implementation.** T-024 below
may test the sample-observed signature boundary with ephemeral synthetic keys and
bytes. It neither relaxes T-019/T-015 nor supplies a production signing contract.

---

## Local lane (open)

### T-017 – Contract manifest governance

- Status: DONE 2026-12-28; the owner accepted the current approval settings on `main`, which are weaker than
  the rule verified on 2026-09-11
- Owner: PACKAGER
- Priority: **merge-blocker for T-014**
- Scope: Add `CODEOWNERS` requiring human-owner approval for the pinned ABI manifest and the three
  contract scripts. Enable branch protection on those paths. Add an `AGENTS.md` clause naming them
  human-approval-only and off-limits to every agent role.
- Rationale: The contract pin was centralized into one manifest file. Without governance the entire
  T-014 approval is defeatable by a single unreviewed edit.
- Done when: Protection is active, an agent-authored edit to a protected path is demonstrably
  rejected, and `AGENTS.md` names the paths.
- **2026-09-11 completion:** The human owner authorized live GitHub protection and approved PR #1;
  it merged as `254cdf6` through a controlled admin bypass, after which admin enforcement was
  immediately restored and verified. A first post-merge probe exposed that zero blanket approvals
  let the shared owner identity satisfy CODEOWNERS. The rule was strengthened to require one
  approval and approval by someone other than the latest pusher. Disposable PR #2 then reported
  `BLOCKED` and `REVIEW_REQUIRED` with no status checks. Evidence and the single-identity operating
  constraint are in `reports/T-017-governance-evidence.md`.
- **2026-12-24 regression:** `main` now requires zero approvals and no last-push approval, so the
  enforcement above is no longer in place as recorded. The owner must restore it or accept the
  weaker rule. See `reports/security-findings.md`.
- **2026-12-28 reopened:** the live settings are unchanged since that entry. To close this again, restore
  both settings and repeat the PR #2 rejection probe, or record the owner's decision to accept the weaker
  rule. The decision below closes it.
- **2026-12-28 owner decision:** the owner accepted the current settings and stays the sole code owner.
  GitHub still requires a pull request and six passing checks, administrators included. It allows a change
  to a protected file, opened from the owner's account, to merge without an approving review. Agents use
  that account, so GitHub cannot tell their pull requests or merges from the owner's. The owner makes the
  merge decision; that is a working rule GitHub does not enforce. The ban on agents editing the contract
  files stays in `AGENTS.md`. The PR #2 rejection probe was not repeated and does not describe these
  settings.

### T-005 – Vault schema and CRUD

- Status: DONE — security-approved with conditions and human-approved 2026-09-11
- Owner: CODER
- Scope: Credential database schema and `IVaultStore` implementation using **synthetic records
  only**, implemented as the versioned single-file store selected by ADR-002. No real key material,
  no DPAPI integration, no plugin or protocol coupling.
- Files: `src/Vault/VaultStore.*`, tests.
- Dependencies: ADR-002.
- Done when: Unit tests cover add, find, list, update-last-used, delete, schema migration, and
  corruption handling, migration failure, unknown-schema refusal, leftover-temp discard,
  restrictive-ACL refusal, and cross-process reader/writer synchronization, against fabricated
  non-key blobs. The tests prove a reader sees only the complete old or complete new snapshot.

> **Storage-engine decision.** ADR-002 selects a versioned single-file store. The plugin-owned
> vault service is the only writer; UI requests route to it and UI reads take a consistent snapshot.
> A path-derived named mutex spans each read-modify-commit sequence. Commit is sibling temporary
> file → flush → `FlushFileBuffers` → handle-bound `FileRenameInfo` replacement; leftovers are
> discarded, never merged. Unknown schema versions and ACLs writable beyond the current user fail
> closed. SQLite is not an approved dependency.

> **2026-09-09 remediation evidence (not completion).** Replaced shared error state with
> per-call results; added bounded RAII locking keyed to opened directory identity, normalized
> existing filenames, hardlink refusal, handle-based owner/DACL validation, explicit snapshot
> and writer operations, and an actual legacy-layout-to-v3 migration. The owner-approved ACL
> exception permits SYSTEM and Administrators alongside the current user. Directory-wide
> serialization is intentionally coarser than filename-scoped locking. Direct Debug and Release
> solution builds, each configuration's vault tests and COM harness, and independently invoked
> contract verification/negative guards all returned exit 0. Tests include two processes,
> actual short-directory and short-filename aliases, abandoned/timeout locks, malformed inputs,
> foreign writable file/directory ACLs with caller access preserved, and failed-rename cleanup.
> The normal build wrapper returned before compilation and is not counted as build evidence.
> T-005 remains IN_PROGRESS: independent security approval and additional adversarial/crash
> acceptance evidence are outstanding. See `reports/T-005-claude-review-handoff.md` for exact
> boundaries, unresolved cases, and reproducible commands. No real credentials or protocol work.

> **2026-09-09 adversarial continuation (supersedes the test gaps above).** Added 12 deterministic
> actual-commit crash cases across CRUD/migration, direct-directory and ancestor rename attempts,
> real file/temp symlink refusal, on-disk generic/inherit-only/deny-plus-allow ACL cases, and
> descriptor-level foreign-owner/null-DACL/callback/object-ACE tests. Reproduced and fixed a
> metadata-only directory-handle rename bypass (now requests FILE_LIST_DIRECTORY), and cleanup
> deleting a competing temp file after failed CREATE_NEW (now tracks successful creation).
> Repaired scripts/build.ps1's null/stale LASTEXITCODE early exit and included vault tests in it;
> isolated regressions prove both contract gates stop compilation on failure. Fresh Debug and
> Release wrapper runs returned 0 with all 12 crash cases and the temp collision regression.
> Windows refused the on-disk foreign-owner fixture with 1307; that case remains a documented
> integration limit, not a pass. Status remains IN_PROGRESS pending independent security review
> and human approval. Detailed evidence: reports/T-005-adversarial-validation.md.

> **2026-09-10 confirmed security blocker (historical; superseded by the verified candidate below).**
> The remaining source-path race was reproduced:
> substituted bytes or a symlink are committed with success, and failed-commit cleanup deletes a
> substituted temp file. --test-substitution returns 1 against the current store; ordinary green
> tests do not override this failure. A fresh read-only investigator and Claude packet review
> agree. Production code is unchanged pending owner approval to amend the explicit MoveFileEx
> requirement to handle-bound rename/cleanup. See reports/T-005-handle-commit-proposal.md.

> **2026-09-11 owner approval and implementation.** The human owner explicitly approved the
> handle-bound ADR amendment. Commit now retains the exclusive `DELETE`-capable temp handle through
> `FileRenameInfo`, with failure disposition applied to that same handle and no pathname fallback.
> Candidate bypass review and all ordered verification gates are now complete; evidence is in
> reports/T-005-handle-commit-fix.md. Status remains IN_PROGRESS pending formal independent security
> approval and human milestone approval.

> **Candidate review correction.** A fresh bypass reviewer found no surviving source-temp or
> pathname-cleanup substitution, but caught an ADR mismatch: the verified implementation uses an
> absolute canonical destination while retaining the pinned directory handle. Directory-relative
> RootDirectory returned Win32 87 and was rejected. ADR-002 now records the tested mechanism.

> **2026-09-11 verified candidate.** Normal Debug and Release wrappers pass all contract, build,
> COM, vault and mock-management gates. The focused Release substitution expectation blocks all
> three original attacks; an independent process cannot replace the live temp across provision,
> migration, add, update or delete, and each legitimate result parses with expected state. Twelve
> CRUD/migration crash cases, hooks-disabled Release, build-wrapper rejection fixtures and
> whitespace checks pass. Current hashes, commands and claim limits are in
> reports/T-005-handle-commit-fix.md. T-005 remains IN_PROGRESS pending formal independent security
> approval and human milestone approval; T-006 and real credential work remain unauthorized.
> A final Claude second-pass review returned no findings; this is corroborating review input, not
> the formal project security approval or human milestone approval.

> **Independent security disposition.** A fresh reviewer returned `APPROVE_WITH_CONDITIONS` for the
> exact hashes and synthetic local-filesystem limits in reports/T-005-handle-commit-fix.md. The
> technical SECURITY gate is satisfied. Human milestone approval remains required; T-006, DPAPI,
> real credentials, plugin/protocol integration, unusual filesystems and power-loss claims remain
> outside this approval.
>
> **Human milestone approval (2026-09-11).** The owner approved T-005 with the exact reviewed
> synthetic-data, local-Windows-filesystem and handle-bound-commit conditions above. This closes
> T-005; it does not broaden approval to real credential data or protocol/plugin integration.

### T-006 – DPAPI-backed key protection

- Status: DONE — SECURITY approved and human-approved 2026-09-11
- Owner: CODER
- Scope: `IKeyProtection` with DPAPI-backed wrapped storage, exercised with **random test buffers
  only**. No credential keys, no plugin coupling.
- Files: `src/Vault/KeyProtection.*`, tests.
- Dependencies: T-005.
- Done when: Protected data is unreadable at rest and wrong-context or tampered data fails closed.
- Review: SECURITY required.
- **2026-09-11 authorization:** Human owner approved T-005 and T-022 and explicitly authorized
  T-006 using random synthetic test buffers only. No credential keys, vault/plugin coupling,
  WebAuthn, Windows Hello, signing, registration, or production release is authorized.
- **Implementation evidence:** Current-user DPAPI wraps a fresh random AES-256-GCM data key for
  each call. The versioned envelope authenticates its header, complete wrapped-key blob, purpose,
  nonce, ciphertext and tag. Random synthetic buffers round-trip; duplicate protection differs;
  wrong purpose and wrong DPAPI entropy fail; one deterministic bit flip at every byte position,
  every truncation and trailing data fail closed. Debug and Release full wrappers and focused Release `/analyze` pass
  with zero warnings/errors. See `reports/T-006-key-protection-review.md`. No cross-user fixture,
  vault persistence, credential material, Hello proof or protocol integration is claimed.
- **Independent SECURITY disposition:** `APPROVE`, with no HIGH, MEDIUM or LOW blocking findings.
  Approval is limited to the current Windows host/current user, random synthetic buffers and this
  key-protection primitive.
- **Human milestone approval (2026-09-11):** The owner approved T-006 within the exact limits above.
  This does not authorize real credentials or vault/plugin/WebAuthn/Hello/signing integration.

### T-010 – Management UI: This PC

- Status: DONE — independently approved and human-owner accepted 2026-09-13; direct specialized
  visual/accessibility inspection remains a documented limitation
- Owner: CODER
- Scope: First WinUI page — provider state, Windows Hello availability, key-protection status,
  local credential count. Static or mock data sources only.
- Done when: It renders from the service layer with no protocol or credential dependency.
- Earlier preparation: `src/App.UI/MockThisPcService.h`, the `--mock-status` branch in
  `src/App.UI/main.cpp`, `tests/unit/ManagementModelTests.cpp` and
  `build/ManagementModelTests.vcxproj` established the fail-closed service boundary before the
  dependency gate opened. See `reports/T-010-mock-status-preparation.md`.
- **Dependency review completed (2026-09-13):** The authorized project-local restore authenticated,
  locked, audited and native-build-tested the 15-package `Microsoft.WindowsAppSDK` 2.4.0 closure.
  That broad meta-package is rejected for T-010 because it unnecessarily adds AI, ML, Windows AI
  Machine Learning, Search, Widgets and DWrite package references. A narrower framework-dependent
  component set — WinUI 2.3.6, InteractiveExperiences 2.1.6 and Runtime 2.4.0 — resolves eight
  packages and passed a fresh-cache locked restore and native MSBuild evaluation/build. See
  `reports/T-010-windows-app-sdk-dependency-review.md` and its hash manifest.
- **Dependency gate approved (2026-09-13):** The owner accepted the exact eight-package closure and
  its Microsoft binary-package license/notice obligations. Direct use of the broad meta-package
  remains rejected. This authorizes the separate framework-dependent WinUI application project with
  synthetic data only; it does not authorize runtime installation, package registration, signing,
  publishing, or any plugin/vault/Hello/credential integration.
- **WinUI implementation (2026-09-13):** `build/AeDaeManagementApp.vcxproj` and
  `src/App.UI/ManagementApp.cpp` now provide a framework-dependent, unpackaged C++ WinUI window.
  It consumes `MockThisPcStatusService`, labels all values as simulated or not queried, exposes
  automation names, scrolls at constrained sizes, disables credential management, and refuses a
  non-synthetic snapshot. The reviewed lock is project-scoped at
  `build/AeDaeManagementApp.packages.lock.json`; its SHA-256 remains
  `82C45DE659CDF37F7164170B426DF75BBF952B93F77CBF592098EC117824724D`.
- **Verification:** Locked restore passed. Full Debug and Release `scripts/build.ps1` runs passed the
  contract verifier and negative guard, all solution builds with zero warnings/errors, COM
  activation, vault crash/concurrency/substitution tests, management-model tests, and synthetic
  DPAPI tests. The Release executable launched into a responsive top-level window titled
  `aeDae — This PC`. No registration, signing, publishing, protocol call, vault access, credential
  operation, Windows Hello query, or key operation occurred. See
  `reports/T-010-winui-implementation.md`.
- **Independent review follow-up (2026-09-13):** `APPROVE WITH NON-BLOCKING FINDINGS`. Confirmed
  theme-resource, accessible grouping, refusal-provenance and deterministic-test gaps were repaired.
  All colors now resolve through WinUI theme resources with page rebuild on theme change; status and
  warning cards use content-view automation peers; live refusal excludes mock provenance; expanded
  tests cover presentation refusal and invalid location metadata. Debug and Release full wrappers
  passed again with zero build warnings/errors. Direct dark/high-contrast, scale, narrow-width and
  screen-reader inspection plus owner review remain. See
  `reports/T-010-T-011-qwen-review-remediation.md`.
- **Independent rereview (2026-09-13):** `APPROVE`; no findings remain in the remediated source.
  The reviewer confirmed all four prior findings closed, the theme-change recursion guard effective,
  the lock/dependency closure unchanged, the security boundary intact, and the remaining external
  inspection limits accurately reported. See `reports/T-010-T-011-qwen-rereview.md`.
- **Human milestone approval (2026-09-13):** The owner accepted the final T-010/T-011 synthetic UI
  milestone with the direct dark/high-contrast, 200% scale, narrow-width and screen-reader checks
  explicitly retained as unperformed limitations. This approval does not authorize package
  registration, signing, publishing, protocol work, Windows Hello, vault, credential or key access.

### T-011 – Management UI: Identity Health

- Status: DONE — independently approved and human-owner accepted 2026-09-13; direct specialized
  visual/accessibility inspection remains a documented limitation
- Owner: CODER
- Scope: Totals, local-only credentials, duplicate candidates, and stated limits of foreign-provider
  visibility. Static or mock data only.
- Done when: Every displayed warning links to its computed rule and source data.
- Current preparation: `src/App.UI/IdentityHealthModel.h` computes totals and local-only,
  single-known-authenticator and same-RP/account duplicate-candidate warnings from synthetic metadata.
  Every warning carries a stable rule ID plus its source credential references; invalid, ambiguous or
  non-synthetic input produces no summary. Tests cover known zero, totals, all three rules, provenance,
  visibility limits and refusal paths. `src/App.UI/ManagementApp.cpp` projects those totals and every
  rule/source link into the synthetic-only management window, preserves the incomplete-visibility
  disclaimer, and fails closed for a refused result. Post-projection Debug and Release full wrappers
  passed with zero build warnings/errors, and the Release window launched responsively. See
  `reports/T-011-identity-health-model.md`. This makes no claim about live or complete
  foreign-provider visibility.
- **Independent review follow-up (2026-09-13):** Warning cards now expose one combined accessible
  name through a `ContentControl` automation peer. The presentation guard and expanded tests prove
  live/invalid results cannot be projected, every local-only fixture record is covered, and empty
  provider/device/location inputs fail closed. Full Debug and Release wrappers passed after repair.
- **Independent rereview (2026-09-13):** `APPROVE`; no findings remain. Direct visual/UIA inspection
  was retained for human disposition as the only remaining T-011 evidence gap.
- **Human milestone approval (2026-09-13):** The owner accepted T-011 together with T-010 under the
  documented inspection limitation and unchanged synthetic-only boundary.

### T-018 – Contract verifier follow-ups

- Status: DONE — all four findings have test or CI evidence on `main`; owner sign-off 2026-12-25
- Owner: CODER
- Scope: Close the non-blocking findings from the T-014 review.
  - **MED-02** — a stabilized (de-prefixed) v2 symbol currently surfaces as
    `Missing required WebAuthn Plugin API symbol`, i.e. the most security-significant possible
    upstream change is indistinguishable from a broken toolchain. Emit a distinct, loud diagnostic.
  - **MED-03** — no CI. Every build and test result to date is implementer-reported. Stand up a
    pipeline that reproduces build, contract verification, and tests independently.
  - **MED-04** — replace `if (-not $?)` error handling with construction that fails by design
    rather than by accident of every failure being a `throw`.
  - **MED-05** — nothing scans `src/`, `build/`, or `artifacts/` for a reference to an
    `EXPERIMENTAL_` symbol, so ADR-001's compile-time prohibition has no build-time check. Add the
    scan to `scripts/ContractCheck.psm1` and a negative fixture case to
    `scripts/test-webauthnplugin-contract-guard.ps1`. Source: `reports/lifecycle-security-review.md` F8.
    **DONE 2026-09-02.** `Invoke-AeDaeSourceCheck` scans `src/` recursively plus `*.map`,
    `*.vcxproj`, `*.props`, `*.def` under `build/` and `artifacts/`. Demonstrated: a probe file
    written to `src/Common/` fails `verify-webauthnplugin-contract.ps1` with
    `Prohibited EXPERIMENTAL_ API reference (ADR-001)`, and both scripts pass on the clean tree.
    MED-02, MED-03, and MED-04 were still open on that date; see the 2026-12-24 status below.
- Done when: Each finding has a test or pipeline artifact demonstrating closure.
- **2026-09-11 continuation:** PR #3 adds a pinned, least-privilege Windows CI matrix, repairs the
  unprotected build wrapper's ambient `LASTEXITCODE` handling, and adds two rejection fixtures.
  Isolated local Debug/Release contract, build and COM gates pass with zero warnings/errors. The
  current-head hosted jobs fail closed before compilation because GitHub's mutable `windows-2025`
  SDK exposes `webauthnplugin.h` hash `91E7218...`, not reviewed hash `8B8897A...`, despite using the
  same `10.0.26100.0` directory. Do not weaken or silently repin the manifest. PR #3 includes
  `reports/T-018-protected-amendment-proposal.md` for human-authored MED-02/MED-05 changes and the
  three acceptable SDK-source decisions. T-018 is not done while CI is red and the protected
  amendments remain unapproved.
- **2026-09-28 check:** PR #3 is still open and its listed Debug/Release hosted jobs
  are red. The immutable SDK-source decision remains outstanding; no manifest
  repin or CI bypass is authorized.
- **2026-09-28 source investigation:** two hash-verified Microsoft C++ SDK
  NuGet packages and the public `microsoft/webauthn` January 2026 headers do
  not provide the exact three pinned plugin-contract headers. See
  `reports/T-018-immutable-sdk-source-investigation-2026-09-28.md`. Neither
  can be substituted into CI without a new reviewed source decision.

- **2026-12-24 update:** the `windows-2025` image still does not match the reviewed headers, and its
  `webauthnplugin.h` hash is the same `91E7218...` seen on 2026-09-11. The parts of PR #3 that do not
  need the SDK are covered by T-025. The contract build itself remains blocked on the SDK-source
  decision. A tested patch for MED-02 is in `reports/T-014-contract-guard-proposal-2026-12-24.md`.
- **2026-12-24 SDK source:** the owner chose Microsoft's hash-pinned 7705 NuGet packages, which hold the
  exact reviewed headers. The contract gates, full build and tests pass in CI for Debug and Release with
  no protected file changed. See `reports/T-018-sdk-source-options-2026-12-24.md`. The source scan still
  misses the unprefixed v2 names; that needs a human-approved change to the protected guard.
- **2026-12-24 v2 names:** the owner accepted the ADR-001 amendment and the guard change that rejects the
  v2 function and structure names with or without the prefix. See
  `reports/T-018-v2-name-guard-proposal-2026-12-24.md`. Hashes (CRLF): `ContractCheck.psm1`
  `8101BEA3...8470`, guard tests `5064360E...4E2E`, manifest `FD235057...CA25`.
- **2026-12-24 status:** this replaces the "remains blocked" and "still misses" wording above. The SDK
  source is decided and PRs #12, #13 and #15 are merged.
  - MED-02: a v2 name without its prefix now fails with `SECURITY CONTRACT CHANGE`, and the guard's
    negative tests cover it (PRs #12 and #15).
  - MED-03: hosted CI runs the contract gates, full build and tests in Debug and Release on the pinned
    SDK (PR #13). `main` now requires those jobs and the four older CI jobs to pass before a merge.
  - MED-04: no `if (-not $?)` check remains in `scripts/`. `build.ps1` runs each gate in its own
    process and checks its exit code; `tests/unit/Test-BuildWrapper.ps1` proves that a failure stops
    the build.
  - MED-05: done 2026-09-02, and extended by PRs #12 and #15.
  - Known limit: the scan cannot see a name built from split strings or an export looked up by ordinal.
- **2026-12-25 owner sign-off:** the owner approved closing T-018 on the evidence above. This does not
  close T-014, whose independent review of the merged guard files is still open. A new finding there
  is tracked under T-014.

### T-025 – Local-lane CI

- Status: DONE — merged in PR #10 and running on every push; owner sign-off 2026-12-25
- Owner: CODER
- Scope: Independent hosted checks for everything that does not compile against the WebAuthn plugin
  headers. This closes part of T-018 MED-03 without weakening or bypassing the SDK pin.
- Files: `.github/workflows/ci.yml`, `tests/source-policy.ps1`,
  `tests/unit/Test-BuildWrapper.ps1`, `experiments/hello-rp/tests/browser.test.mjs` and its README.
- Done when: the website, both experiments, the source policy, the build-wrapper test, and the vault,
  key-protection and management-model tests pass on hosted runners in Debug and Release.
- Not covered: the plugin, app, COM harness, WinUI app and contract gates. A green run is not
  evidence for the pinned SDK contract and does not close T-018.
- Evidence (2026-12-24): all four jobs passed at `19c1a61`. This is the first run of the vault and
  key-protection tests outside the owner's machine. The first run also showed that
  `Test-BuildWrapper.ps1` returned a simulated failure's exit code after passing; it now returns 0.
- **2026-12-25 owner sign-off:** PR #10 merged as `890a169` at the owner's request, and the owner
  approved closing this task. The CI run on `main` at `5529846` passed all six jobs.

### T-022 – Lifecycle design revision (closes lifecycle review F1–F7, F9–F12)

- Status: DONE — security-approved and human-approved 2026-09-11
- Owner: ARCHITECT
- Priority: high — pays down T-016's design debt while the protocol lane waits on T-019.
- Scope: Revise `reports/operation-lifecycle-design.md` so that every finding in
  `reports/lifecycle-security-review.md` except F8 is closed. Apply each finding's `Fix:` line
  literally; add nothing beyond it. Add sections `Synchronization`, `Authenticated cancellation`,
  `Timeouts and limits`, and `Logging and zeroization`. End with an appendix table
  `Finding -> Section`. Keep the file under 300 lines and design-only: no code, no envelope bytes,
  no Hello, vault, or crypto detail. Update `tests/integration/OperationLifecycleTestPlan.md` rows
  OL-001 through OL-007 with the extended evidence each finding's `Test:` line names; rows OL-010
  through OL-013 are already present.
- Files: `reports/operation-lifecycle-design.md`, `tests/integration/OperationLifecycleTestPlan.md`.
- Dependencies: none. This task does not depend on T-015 or T-019: none of the findings concern the
  signed byte sequence.
- Model guidance: a mid-tier model is sufficient. Supply only the two files above plus
  `reports/lifecycle-security-review.md` and `reports/operation-signature-gate-design.md`.
- Done when: every F-ID except F8 appears in the appendix table pointing at a real section; the
  design still forbids implementation in its `Out of scope` section; a Security re-review of
  `reports/lifecycle-security-review.md` records each finding closed.
- Review: SECURITY required.
- **Status note (2026-09-02):** first revision written and re-reviewed. The re-review returned
  APPROVED_WITH_REQUIRED_CHANGES with four findings (R1 HIGH, R2–R4 MEDIUM); all four were applied.
  The document is 280 lines — the original 200-line guidance was raised to 300 because R1's
  correction and the R3 leak policy needed the space, not because of prose bloat. Awaiting human
  owner sign-off. One residual risk is deliberately left open and routed to T-019.
- **Fresh approval check (2026-09-11):** hostile Claude re-review returned `APPROVED`; F1–F12 are
  CLOSED, with no new findings, required changes or additional pre-implementation tests. This
  confirms the technical design gate only. Human sign-off and the T-019/T-015 implementation pause
  remain.
- **Human design approval (2026-09-11):** the owner approved T-022 and accepted its documented
  residual risk. This closes the design revision only; lifecycle implementation remains paused on
  T-019/T-015.

### T-020 – aeDae public website (`web/`)

- Status: DONE 2026-12-30 — repeat review findings fixed and human-owner approved
- Owner: CODER
- Scope: Static marketing and documentation site for the five aeDae public surfaces
  (`aedae.tech`, `aedae.world`, `aedae.life`, `aedae.live`, `aedae.online`).
  Confined entirely to `web/`. No changes to `src/`, `tests/`, `reports/`,
  `scripts/`, `external/`, or authenticator code.
- Files: `web/` — `build.mjs`, `README.md`, `spec/`, `src/`. `web/dist/` and
  `web/preview/` are generated output, gitignored, and not part of the diff.
- Prohibited: No DNS, hosting, registrar, email, analytics, CDN, or deployment
  configuration. No network calls at build or runtime. The build emits static
  HTML/CSS with no JavaScript on any page. No modification to files outside
  `web/`.
- Dependencies: None. Independent of the protocol lane and the local lane's
  vault/UI work.
- Done when: `node build.mjs`, run from `web/`, succeeds and reports 15 pages
  across 5 surfaces; the validation gates demonstrably reject an unsourced
  claim, a reference to `aedae_handoff_v1_3_final.md`, and any
  `data-status="built"` claim, then pass cleanly once each is removed;
  `git diff --check` is clean; apart from this task entry, the diff touches
  only `web/`; and the human owner reviews and approves the pull request.
- Review: Human-owner approval is required before merge under the `AGENTS.md`
  merge gate. No SECURITY review is required for this phase: it collects no
  user data and contains no client-side scripts or network calls. Reopen this
  line if a later phase adds any of those.
- **2026-09-11 review disposition:** DENIED. The unsourced-claim negative gate can accept an
  unsourced claim; the candidate mixes T-020, T-021 and an unapproved partial redesign; the original
  commit is not narrowly scoped; and contrast, touch-target and heading-hierarchy defects remain.
  Exact repairs and passing/non-passing evidence are in reports/approval-gate-register-2026-09-11.md.
- **2026-09-13 repair candidate:** `cx/t020-narrow-review` was reconstructed from the pre-website
  parent as a web-only two-commit review unit ending at `ffd98a3`. Structured claim validation now
  rejects the adjacent-source false negative, all 15 routes require exactly one `h1`, status and
  accent contrast gates cover light and dark modes, and navigation targets require at least 44 px.
  The focused suite passes 45 assertions; the build reports 15 pages across 5 surfaces; and
  `git diff --check 335d28c..ffd98a3` is clean. Playwright checks at 1440, 1024 and 390 px covered
  tech, world and online; the 390 px live measurement reported no horizontal overflow, 45–46 px
  nav targets, one `h1`, and zero console errors. The candidate uses approved spec 02 and excludes
  T-021 deployment files and proposed spec 07. This is implementation evidence, not the required
  repeat independent UX/general review or human merge approval.
- **2026-12-30 repeat review and repair:** a session that did not write the site reviewed `web/` as merged on
  `main` (`a575e0c`), using approved spec 02. The five 2026-09-11 denial reasons: claim validation, contrast,
  touch targets and headings hold. The narrow-diff condition was not met when the site merged together with
  T-021 files and proposed spec 07; the owner's approval would accept that history. New findings, all fixed:
  - The logo overflowed its frame. Four homepages scrolled sideways at 1024 px and two at 320 px, and hero
    captions rendered at body size.
  - The page validator accepted event handlers, embeds, remote images, `javascript:` links and altered status
    chips. It now accepts only listed elements, attributes and internal links.
  - Some claims were out of date or cited no real file. The build now requires cited files to exist.
  - All pages of a surface shared one title, and subpages marked the homepage link as the current page.

  Checks: 77 assertions pass; 15 pages across 5 surfaces build; the unsourced, handoff and `built` gates each
  failed `node build.mjs` and passed once removed; Chromium at ten widths from 320 to 1440 px, light and dark,
  under the preview security headers, showed no overflow, low contrast, console error or external request.
  The same session made the fixes, so nobody else has reviewed them yet.
  Open for the owner: `aedae.world` direction claims cite "aedae venture positioning", which is not a
  document in this repository.
- **2026-12-30 closed:** the owner approved the website and had PR #23 merged as `e6ea32b`, after all ten
  checks passed at `61382b9`. The automated Codex review of that commit had no findings; no person or other
  session reviewed the fixes. The approval accepts that and the original mixed merge. The `aedae.world` source above stays open as a follow-up. Deployment stays under T-021.
- **2026-12-30 source follow-up closed:** the `aedae.world` direction claims now cite
  `web/spec/08-positioning.md`, which records the already approved wording and adds none. The build now requires
  every claim except `practice` to cite a repository file. The live previews still show the old source label
  until they are next published.

### T-021 – Cloudflare Pages temporary preview deployment

- Status: DONE 2026-12-30 — five temporary previews are live and the owner chose to keep them
- **2026-10-01 continuation:** local Git history records preview integration merged
  as PR #6 (`ef173ca`). The existing `280c9f0` preview checkout has the same
  `web/` tree; 46 website assertions and preparation of five 18-file bundles
  passed again. Live publication remains unverified and separately authorized.
  See `reports/continuation-2026-10-01.md` for current checks and remaining owners.
- Owner: PACKAGER
- Scope: Prepare five independent Cloudflare Pages preview deployments for the
  `web/` surfaces using `web/deploy/`. Publish only temporary `*.pages.dev`
  URLs for `aedae-tech`, `aedae-world`, `aedae-life`, `aedae-live`, and
  `aedae-online`.
- Files: `web/build.mjs`, `web/README.md`, `web/spec/05-repo-and-deployment-plan.md`,
  and `web/deploy/` only.
- Prohibited: No custom-domain binding, DNS, registrar, email, analytics,
  CDN, or production-domain changes. No credentials in source or commands.
- Dependencies: T-020 build output; human-owned Cloudflare authentication on
  the operator's machine.
- Done when: Each Pages project deploys successfully, each temporary URL
  returns the expected homepage and stylesheet, all five surfaces are visually
  checked, and no DNS or custom-domain operation has occurred.
- Review: Human owner approval is required before any domain-binding step.
- **2026-09-13 local packaging repair:** `web/deploy/prepare.ps1` now produces five self-contained
  preview bundles, each with its selected homepage at `/`, the shared stylesheet, security headers,
  and all five root-relative surface routes. Two consecutive local preparations succeeded; each
  bundle contained 18 files and all required routes. A locally served tech bundle returned HTTP 200
  for `/`, all five surface roots and `/assets/styles.css`; Playwright followed its world navigation
  with zero console errors. No Wrangler authentication, Pages project creation, upload, DNS, custom
  domain or other network operation was performed. T-021 remains IN_PROGRESS pending separately
  authorized live preview deployment and visual verification of the resulting `*.pages.dev` URLs.
- **2026-12-30 published:** the owner approved publishing. The site at `fc00e3f` went to five new Pages
  projects through the owner's Cloudflare connector, not `web/deploy/deploy.ps1`, because this container has
  no Wrangler login. `deploy.ps1` itself is still untested against Cloudflare. The upload checked every file
  against the local `prepare.ps1` output first.
  - Live at `aedae-tech.pages.dev`, `aedae-world.pages.dev`, `aedae-life.pages.dev`, `aedae-live.pages.dev`
    and `aedae-online.pages.dev`. They are public and may be indexed by search engines.
  - All 17 served files on each site match the local build, and the six security headers are present. In
    Chromium the five homepages loaded styled, with no sideways scroll at 390, 1024 or 1440 px, no console
    error and no outside request. Desktop screenshots of all five were inspected.
  - No custom domain, DNS, email or analytics was configured. The sites use static files only, which
    Cloudflare serves free on every plan.
  - Update the same day, at the owner's request: heading lines were so tight that letters touched, so their
    line height is now 1.05. The new stylesheet was published to all five sites the same way, and the file,
    header and browser checks above were repeated.

---

## Protocol lane (paused — external dependency, now precisely posed)

### T-019 – Resolve the operation-signing envelope

- Status: IN_PROGRESS — research complete, awaiting upstream answer
- Owner: ARCHITECT
- Investigated 2026-09-08. Output: `reports/T-019-operation-signing-envelope-finding.md`.
- Scope: Determine the exact byte sequence the platform signs for plugin operation requests. Open
  an issue against `microsoft/webauthn`, and in parallel record what the Microsoft Passkey Manager
  sample actually constructs and verifies.
- Candidate finding (**not contractual**): the sample verifies over exactly
  `[pbEncodedRequest, pbEncodedRequest + cbEncodedRequest)` — the raw CTAP2 CBOR request, no framing,
  no other struct field. Digest SHA-256 supplied as a hash to `NCryptVerifySignature`; padding
  selected from the key blob's `Magic` (`BCRYPT_PAD_PSS`, SHA-256, salt 32 for RSA). Observed in the
  `PasskeyManager` sample; absent from the pinned headers and from Microsoft documentation.
- **Neither "Done when" branch is met.** The envelope is not documented well enough for T-015 to
  bind to, and it is not established as unobtainable either — it is unconfirmed. The task closes when
  Microsoft confirms or rejects the construction.
- Open gaps, all requiring upstream answers rather than local decisions:
  - **G1** the envelope binds no transaction identity — `transactionId`, `hWnd` and `requestType`
    are all outside the signature, so a signed request is replayable into any transaction. This
    widens R1: there is not merely no freshness value, there is no transaction binding at all.
    G1 does **not** close on an answer that merely assigns replay defence to the plugin. A
    retired-transaction-ID set only rejects replays it still remembers, so it fails across process
    restart, crash, and fresh instances. Closing G1 additionally requires documented uniqueness and
    lifetime semantics for `transactionId`, or a platform freshness value, or documented scoping of
    requests to an instance/process/session/registration. Otherwise it stands as a limitation
    requiring explicit human risk acceptance.
  - **G2** the cancellation struct carries a signature but no message to sign, and the reference
    sample never reads it. T-015's "equivalent authentication" rule is unimplementable as written
    and must be re-decided.
  - **G3** the construction is sample-derived, not normative. It can drift without a header change,
    which the contract guard cannot catch. Verification failure must be reported loudly as possible
    upstream drift.
- Communication status verified in Gmail: the original clarification was sent on 2026-09-04, and
  the sharper confirm-or-reject follow-up—including the precise G2 cancellation and G1 replay/
  transaction-binding questions—was sent in the same thread on 2026-09-11 at 17:22 ET. Gmail
  message ID: `1a092905b447e002`. No Microsoft reply was present before the follow-up. The only
  remaining T-019 dependency is Microsoft's upstream response.
  - Send-ready text: `reports/fido-dev-email-ready.md` (subject + body, paste into mail).
  - Full context and evidence boundary: `reports/microsoft-v1-envelope-clarification-request.md`.
  - Channel, verified 2026-09-08: email to `fido-dev@microsoft.com` was treated as the only sanctioned
    route. The `microsoft/webauthn` README names that address for API-adoption and clarification
    questions, and the repository has GitHub **issues disabled** (`has_issues=false`; `gh issue list`
    refuses). The GitHub-issue route on that repo is withdrawn, not deferred.
  - Superseded 2026-09-17: with no reply after both emails, opened
    [microsoft/Windows-classic-samples#431](https://github.com/microsoft/Windows-classic-samples/issues/431)
    against the `PasskeyManager` sample directly (the same three questions, condensed). That repo has
    issues enabled where `microsoft/webauthn` does not, so it is a second channel, not a substitute for
    the email thread — the email stays open pending reply.
  - Not to be filed as a vulnerability report. This is a contract, documentation and supportability
    question; no exploitable defect has been demonstrated.
  - **2026-09-28 public-channel check:** issue #431 remains open with no reply
    shown. This does not check the private email thread and does not close G1/G2/G3.

### T-015 – Operation signature-verification gate design

- Status: PAUSED
- Owner: ARCHITECT
- Paused on: T-019. A candidate envelope exists but is sample-observed. This task's completion
  condition requires a gate bound to an official envelope with no fallback behaviour, which an
  unconfirmed construction cannot satisfy.
- Scope: Fail-closed ordering for authenticating platform operation and cancellation requests
  before all protocol side effects.
- Required once T-019 returns an answer: specify verification over the confirmed byte sequence; rule
  on G2 (either specify the cancellation envelope and fail closed, or downgrade cancellation to an
  explicitly unauthenticated non-destructive signal); record G1's disposition, which is a human risk
  acceptance unless Microsoft documents a lifecycle guarantee; require a loud distinct diagnostic
  for G3 drift.
- Output: `reports/operation-signature-gate-design.md`. Its ordering rules, failure behaviour and
  implementation boundary remain drafted and sound; only the envelope specification is missing.
- Note: the `PasskeyManager` sample is **not** a security reference for this task. It decodes before
  verifying, raises Hello UI regardless of the verdict, never consults the stored result, and
  fails open when the key is unavailable. See the finding's "The sample is not a security
  reference" section.

### T-016 – Transaction lifecycle and lock-state design

- Status: PAUSED
- Owner: ARCHITECT
- Paused on: T-015 (implementation). The design itself was reviewed 2026-09-02 and returned
  BLOCKED — see `reports/lifecycle-security-review.md`. Its findings are closed by T-022 and
  T-018 MED-05 in the local lane, neither of which waits on T-019.
- Scope: Operation state machine, cancellation race semantics, conservative lock-state semantics,
  COM lifetime ownership, unload constraints.
- Output: `reports/operation-lifecycle-design.md` and test-plan stubs.

### T-004 – Plugin registration manager

- Status: PAUSED
- Owner: CODER
- Paused on: T-015, T-016.

### T-007 – Windows Hello user verification wrapper

- Status: PAUSED
- Owner: CODER
- Paused on: T-019/T-015. No Windows Hello invocation is authorized while the protocol lane is
  paused. The 2026-09-08 investigation narrowed *why* this is paused but does not release it: the
  evidence for the UV path is sample observation on the same footing as the operation envelope.
- A stable verification path appears to exist on the API surface. Stable v1
  `WebAuthNPluginPerformUserVerification` returns a response that the sample verifies as a signature
  over the encoded request buffer, using `WebAuthNPluginGetUserVerificationPublicKey`. The
  experimental v2 `pbBufferToSign` field therefore appears unnecessary, so ADR-001 costs nothing
  here. Source: `reports/T-019-operation-signing-envelope-finding.md`.
- Same epistemic caveat as T-019: the UV response envelope is sample-observed, not documented. Do
  not treat it as contractual. The implementation must verify and fail closed, so an envelope
  mismatch surfaces as a refused operation rather than a silent bypass.
- Requirement beyond the sample: the UV response signature must be verified and **gated on**. The
  sample stores the verdict without acting on it and skips UV entirely when its mock vault is
  already unlocked. Neither behaviour is acceptable here.
- Review: SECURITY required.

### T-008 – Credential creation path

- Status: PAUSED
- Owner: CODER
- Paused on: T-015, T-016. Also requires T-005 and T-006.
- Review: SECURITY required.

### T-009 – Assertion path

- Status: PAUSED
- Owner: CODER
- Paused on: T-015, T-016. Also requires T-006, T-007, T-008.
- Review: SECURITY required.

---

## Completed or in review

### T-001 – Initialize repository and build baseline

- Status: IN_REVIEW (awaiting human owner sign-off)

### T-002 – Import and map Microsoft sample patterns

- Status: IN_REVIEW
- Owner: ARCHITECT
- Scope: Document which Passkey Manager sample components are adopted, adapted, or intentionally
  excluded. Mapping work is documentation only and authorizes no protocol implementation.
- Output: `reports/sample-mapping.md`.
- Done when: The architecture identifies plugin activation, registration, authenticator operations,
  cancellation, concrete test points, and the SDK/API-version gate; every pattern is classified as
  adopted, adapted, or excluded; and planned tests are not presented as executable evidence.
- **Resolved header record:** `reports/sample-mapping.md` and
  `reports/webauthnplugin-contract.md` both record that the locked local SDK exposes
  `webauthnplugin.h`; the latter pins its path and SHA-256. Any future mismatch is a contract
  verification failure, not a reason to infer or recreate declarations.
- **2026-09-13 denial repair:** The original acceptance criteria are restored above. The mapping now
  covers all six required areas, explicitly excludes the sample's fail-open signature ordering,
  transaction-ID-only cancellation, mock credential state, UV bypass and operation bodies, and
  distinguishes current executable/build-only evidence from OL-001 through OL-015 future test
  specifications. T-002 remains IN_REVIEW pending a fresh architecture/readiness review and human
  disposition; no protocol lane task is unpaused.

### T-003 – COM plugin skeleton

- Status: IN_REVIEW

### T-013 – MSIX package and release checks

- Status: DONE — deterministic unsigned bootstrap candidate verified, Claude-approved, and
  human-approved 2026-09-13
- Owner: PACKAGER
- Scope: Produce and validate a deterministic, unsigned x64 developer MSIX for the bootstrap
  status application only. Signing, installation, publishing, production identity/assets,
  plugin registration, protocol operations, credentials, and Windows Hello remain prohibited.
- Done when: two complete Release build/package runs produce byte-identical packages; MakeAppx
  successfully unpacks both exact outputs; required entries, developer-asset dimensions, manifest
  semantics, Release hardening, and absence of `AppxSignature.p7x` are verified; negative version
  and output-path tests fail closed; an independent packaging review and the human owner approve
  the candidate.
- **2026-09-13 repair evidence:** repeated full Release gates and MakeAppx packing passed, and all
  payload hashes matched, but MakeAppx's current-time ZIP metadata broke reproducibility. A .NET
  archive rewrite made hashes match while MakeAppx unpack rejected the result with `0x80511007`
  because its required data-descriptor layout was lost. The safer in-place patch discovered that
  MakeAppx emits ZIP64 sentinels and failed closed rather than guessing. The autonomous three-cycle
  repair limit is now reached. `reports/T-013-packaging-blocker.md` records the exact evidence and
  bounded ZIP64-aware next repair. At that point no generated package was accepted as a candidate.
- **2026-09-13 authorized resolution:** the ZIP64-aware in-place timestamp normalizer now preserves
  MakeAppx's data descriptors. Two complete Release build/package runs produced byte-identical
  18,509-byte packages with SHA-256
  `192871d6839a243343ab1e56e70c52d0dc94e2901f16603b03dcf0006d318fb6`. MakeAppx
  10.0.26100.7705 successfully unpacked both exact outputs; all seven entry hashes, normalized
  timestamps, asset dimensions, manifest semantics, sidecars, signature absence and PE hardening
  checks passed. Invalid versions and external output paths failed closed. Evidence and reviewer
  questions are in `reports/T-013-packaging-review.md`. At that point T-013 remained `IN_REVIEW`
  pending independent packaging review and human approval.
- **2026-09-13 independent review:** Claude's first pass found two medium defects: non-atomic
  timestamp finalization and an EOCD false-positive gap. Both were fixed with same-directory
  temporary output plus `File.Replace` recovery backup and an exact EOF/comment-length check.
  Adversarial probes confirmed a forced temporary-write failure preserves the original hash and a
  fake EOCD signature inside a valid comment is ignored. Two fresh full Release/package runs still
  produced SHA-256 `192871d6839a243343ab1e56e70c52d0dc94e2901f16603b03dcf0006d318fb6`,
  and MakeAppx unpacked both. Claude's second pass returned `[]` and closed both medium findings,
  with no critical, high, or new medium issue. At that point only final human approval remained.
- **2026-09-13 human approval:** the owner approved the final post-review candidate. This closes
  T-013's unsigned developer-bootstrap scope only. Signing, installation, publishing, production
  identity/assets, plugin registration, protocol operations, credentials, and Windows Hello remain
  separately gated and are not authorized by this approval.

### T-014 – Security review of the WebAuthn Plugin contract

- Status: DONE 2026-12-28 for the approved scope below; the guard fix is merged and reviewed, and T-017 is
  closed by the owner's decision
- Approved scope: compiler-bound SDK/header contract integrity plus bootstrap COM lifetime.
- Explicitly **not** covered: signature-envelope semantics, request authentication, transaction
  state machines, cancellation races, registration, credential handling, signing, Hello, or v2.
- Note: the two HIGH findings belong to T-015 and T-016. Their open status is not a reason to hold
  T-014 open; the original completion criteria were circular and have been narrowed accordingly.
  T-017's governance/rejection requirement was met on 2026-09-11. The rule was
  later weakened, and the owner accepted the weaker rule on 2026-12-28, see T-017.
  The independent review of the protected files is recorded in the 2026-12-28 entries below.
- **Frozen review input (2026-09-11):** `reports/T-014-protected-diff-review-packet.md` records the
  exact SHA-256 of all four protected files, the 30-insertion/two-deletion diff, local Debug/Release
  evidence, hosted-CI evidence boundary and five required adversarial review questions. It is a
  packet, not an approval; the protected candidate must not be changed or merged by an agent.
- **2026-09-28 re-review (historical candidate):** independent review returned
  `APPROVE_WITH_REQUIRED_CHANGES` because the source scan suppressed file-read
  errors. That finding and its former hashes are historical; see
  `reports/security-findings.md`. T-014 remains IN_REVIEW for the current
  protected-file candidate, not for an unapplied scanner fix.
- **Remediation applied (commit `8ddf603`, 2026-09-29):** both
  `Select-String` scan sites in `scripts/ContractCheck.psm1` now use `-ErrorAction Stop`, and
  `scripts/test-webauthnplugin-contract-guard.ps1` adds a negative fixture that holds a selected
  source file open with `FileShare.None` and requires `Invoke-AeDaeSourceCheck` to throw. The
  four current hashes and remaining review questions are recorded in
  `reports/T-014-current-review-packet-2026-09-28.md` (updated 2026-11-18).
  On 2026-11-18, `tests/contract-locked-propagation.ps1` proved that both
  `verify-webauthnplugin-contract.ps1` and `build.ps1` exit 1 when a selected
  source file is locked; the fixture was removed afterward. Independently
  reviewing the exact protected diff remains open. On 2026-11-18, the human
  code owner recorded approval in a PR #7 comment at `18b6074`; GitHub does
  not allow the PR author to submit a formal Approve review on their own PR.
  This sign-off does not close the remaining T-014 gates.
- **2026-12-24 independent review:** `APPROVE_WITH_REQUIRED_CHANGES`. The SDK pin can be bypassed in
  a project file, and the source scan skips some compilable files. See `reports/security-findings.md`
  and the tested patch in `reports/T-014-contract-guard-proposal-2026-12-24.md`. T-014 stays open
  until the code owner applies the fix and the new hashes are reviewed.
- **2026-12-24 fix proposed:** the proposal is applied unchanged on `ce/t014-contract-guard` at the
  owner's request, pending code-owner approval. New SHA-256 values (CRLF checkout):
  `scripts/ContractCheck.psm1`
  `4E17C46FA1B06116FB5D0CA90A821D1166BBBD018B4D2A2DD77991A62E67AD39` and
  `scripts/test-webauthnplugin-contract-guard.ps1`
  `8EAFE71EE62ABFF45AE6D9B66A16421DE24EDDDD1F157172EE1EE76D3FCFB6F6`. The manifest and verifier are
  unchanged. The guard's negative tests and `tests/contract-locked-propagation.ps1` pass against the
  pinned SDK. With Debug and Release running in parallel, each failed one VaultStoreTests case
  (`legitimate commit caller succeeds after blocked attack` and `actual commit checkpoint reached`).
  Both passed when run one at a time on the same tree. The Debug cause was not established.
- **2026-12-24 fix merged:** the owner approved PR #12 and it merged as `810aab9`, so the "pending
  code-owner approval" wording above is historical. PR #15 (`ba00357`) then changed the module, its
  tests and the manifest again to reject the unprefixed v2 names, also with owner approval. PR #14
  changed the VaultStoreTests timing described above. The files to review are now (SHA-256, CRLF):
  - `scripts/ContractCheck.psm1`
    `8101BEA334236C5E12F33A45A3D29CB4DFD9AE1B7CF466C59A36F810D0A68470`
  - `scripts/test-webauthnplugin-contract-guard.ps1`
    `5064360E4637BD54F959E0D99F69862C3F12850463DAB7B4F2D1E537652D4E2E`
  - `scripts/verify-webauthnplugin-contract.ps1`
    `829B4F0D7AB801127CFC5DC9D7544D19996E5D667C3F3BD0D305292065CDC3DF`
  - `reports/webauthnplugin-abi-manifest.json`
    `FD235057BD300964FDF7DAB5EE37515EDF63BCA18DFBBAFA016F917915D9CA25`
- **2026-12-28 review of the merged files:** `APPROVE_WITH_REQUIRED_CHANGES`. The guard still accepts
  project changes that compile a different `webauthnplugin.h`, and the source scan still skips files a
  project can compile. Neither is present in the repository. See the 2026-12-28 section of
  `reports/security-findings.md`.
- **2026-12-28 fix merged and reviewed:** PR #20 merged as `049cd6b` with the code owner's approval at
  `6550c8b`. It addresses the five findings of the review above, except that nothing checks the manifest's
  `architecture` field (part of LOW finding 4). The protected files are now (SHA-256, CRLF):
  - `scripts/ContractCheck.psm1`
    `8C2E5C5E9305CB3953A47D4515092C9073AED7248A3C236CC141900EA13566F4`
  - `scripts/test-webauthnplugin-contract-guard.ps1`
    `25581EE67C23C85BC0B1FDF99B86A5E2DF859273D9B39AA3387CAFFFF54DC636`
  - `scripts/verify-webauthnplugin-contract.ps1`
    `DC4AF149B36152D6C07E0E45A91D1513729DDFB7809033B68D099D8B3CB18C62`
  - `reports/webauthnplugin-abi-manifest.json`
    `254AB785BFEE62E6097C6AA1A9A45C46045973179A4998DC5AC10C3F862EBD68`

  A Claude session that did not write the fix confirmed these hashes and all 13 changed files at `6550c8b`,
  with no blocking findings. Its full notes are not published. Debug and Release contract builds passed on
  hosted Windows for the PR and for `049cd6b`. Both PR logs show that the symbolic link test ran.
- **COM lifetime:** the same reviewer read the bootstrap code and tested its failure paths and four concurrent
  threads. It found no lifetime defect, and `src/` has not changed since.
- **2026-12-28 closed:** T-017 was the last open condition. The owner closed it by accepting the current
  approval settings, not by restoring enforcement.
- **Known gaps in the guard work:** names built from split strings and lookups by ordinal are an accepted
  limit. One LOW finding in an unprotected source file is open; it is not a lifetime defect. `build.ps1`,
  `ci.yml` and `install-pinned-sdk.ps1` are not in `CODEOWNERS`. T-015 and T-016 stay blocked as before.

### T-012 – Final security review gate

- Status: PAUSED
- Paused on: the protocol lane.

---

## Prohibition (binding on all lanes)

No task may implement WebAuthn request decoding, cryptographic signing over real credential
material, Windows Hello invocation, plugin registration with Windows, credential metadata
mutation, any WebAuthn plugin v2 API, or any `EXPERIMENTAL_`-prefixed API, until the protocol lane resumes and its tasks pass
security review.

**Narrow T-023 exception, owner-approved 2026-09-28:** A browser may invoke the
standard WebAuthn registration/authentication APIs on the loopback-only experiment
origin after an explicit user gesture. A pinned, reviewed RP library may parse and
verify those browser responses for this experiment only. This exception does not
authorize native/plugin Hello calls, private-key access or storage, plugin request
decoding, plugin registration, credential metadata mutation in the product vault,
production identities, signing code, or any experimental plugin API. No automated
test may trigger a real Windows Hello prompt; virtual authenticators only. The
security reviewer must approve T-023's implementation before it is marked DONE.

**Narrow T-024 exception, owner-approved 2026-09-29:** An isolated, offline
experiment may generate ephemeral synthetic signing keys and requests to test
which fields are and are not authenticated by the sample-observed envelope.
It may not import a platform key, call WebAuthn/plugin/Hello APIs, decode a
WebAuthn request, use real credential material, register a plugin, change
production code, or serve as a verifier implementation. T-019, T-015, and the
binding prohibition above remain in force. Security review is required before
T-024 is DONE or its conclusions are used in a design decision.

**Narrow T-026 exception (A1 approved 2026-12-30 UTC, planning only).** The scope in
[section 2 of the observation plan](reports/T-019-sample-observation-test-plan-2026-12-30.md#2-approvals-needed-before-anything-runs)
applies only to T-026. The exception remains inactive until the owner grants A2, A3
and A4 for the same non-production machine and the security reviewer clears the
planned changes. A1 alone permits no downloads, machine changes or test runs.
The production prohibition and ADR-001 remain in force.

Schema work, storage-engine work, key-protection work against random buffers, and UI work using
synthetic non-credential records are **permitted** and do not constitute credential storage.

Per ADR-001, a task instructing an agent to implement a WebAuthn plugin v2 API, with or without the
`EXPERIMENTAL_` prefix, or any other `EXPERIMENTAL_` API is invalid. Refusing
it is correct behavior under `AGENTS.md`.

### T-023 – Isolated Windows Hello relying-party proof of concept

- Status: DONE for the local experiment only — virtual-browser checks, security
  review, dependency audit, and native baseline passed 2026-09-28. Real Windows
  Hello validation and any production launch remain unverified and unauthorized.
- Owner: CODER; SECURITY review recorded in `reports/security-findings.md`.
- Scope: Independent, loopback-only RP demo using the browser's standard
  WebAuthn API and a pinned verification library. Synthetic accounts and
  public credential records stay in memory. No plugin, vault, public website,
  release packaging, or protected ABI contract file changed.
- Files: `experiments/hello-rp/` and focused tests, this task entry,
  `reports/ADR-003-windows-hello-rp-track-proposal.md`, and the T-023 section
  of `reports/security-findings.md`.
- Evidence: `npm test` passed five groups including virtual registration,
  authentication, UI buttons, and negative cases; `npm audit --omit=dev`
  reported zero advisories; `scripts/build.ps1 -Configuration Debug` passed
  contract guards, native build, and harness/unit tests. A manual Hello test
  is optional, owner-initiated, and recorded separately.

### T-024 – Isolated operation-signature boundary lab

- Status: DONE for the isolated synthetic lab only — scoped review and tests
  passed 2026-09-29; T-019/T-015 remain blocked and production use prohibited.
- Owner: CODER; SECURITY review required.
- Scope: `experiments/operation-signature-boundary/`, this task entry, and a
  focused section in `reports/security-findings.md`. Use only Node built-in
  cryptography and generated ephemeral keys; no SDK, Windows API, plugin,
  credential, vault, network, or production code interaction.
- Acceptance: tests with freshly generated keys prove that changing the signed bytes is
  rejected while changing unsigned transaction/context fields is not detected
  by signature verification alone. Document that this is a model of the
  sample-observed input, not a platform exploit or contract. Identify what
  additional broker guarantee or new signed envelope would be needed for
  production, with G1/G2/G3 still unresolved.
- Non-goal: implement T-015, a replay defense, cancellation authentication,
  a platform verifier, or any launch-ready plugin behavior.
- Evidence: `npm test` passes six cases; the native Debug build and contract
  guards pass. Review disposition is recorded in `reports/security-findings.md`.

### T-026 – Isolated Windows passkey sample compatibility study

- Status: PAUSED pending owner approvals A2 through A4 and security review.
- Owner: ARCHITECT
- A1 approved 2026-12-30 UTC. The owner approved adding this study to the plan.
  A2 covers the named machine, A3 covers setup and registration, and A4 covers
  dependency downloads. Each requires separate approval.
- Scope: Follow `reports/T-019-sample-observation-test-plan-2026-12-30.md` using
  only the pinned Microsoft sample, synthetic accounts and the loopback page in
  `experiments/hello-rp/`. Keep all experiment code out of `src/` and release builds.
- Acceptance: Record the Windows build and an answer or explicit unknown for each
  of Q1 through Q4 in `reports/T-019-operation-signing-envelope-finding.md`.
  List every control and require all to pass. Document cleanup and security review
  of the changes, scripts and conclusions before using any result in a design.
- Observations apply only to the tested build. T-019 still needs an upstream answer
  and T-015 stays blocked. This study cannot authorize a production verifier.
