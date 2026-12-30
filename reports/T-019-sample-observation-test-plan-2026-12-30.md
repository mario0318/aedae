# T-019 test plan: observe request signing with Microsoft's sample app

Date: 2026-12-30
Status: PAUSED. A1 approved 2026-12-30 UTC for planning only. A2 through A4 remain pending.
Owner: ARCHITECT. Security review is required before the results are used in any design.

## 1. What this answers

Windows signs each request it sends to a passkey plugin, but Microsoft does not document which bytes
the signature covers. This plan measures that on a real Windows machine, using a modified copy of
Microsoft's `PasskeyManager` sample. No aeDae product code is involved.

| # | Question | Gap in the T-019 finding |
| --- | --- | --- |
| Q1 | Which bytes, hash and padding does the create/sign-in signature use? | G3, unconfirmed construction |
| Q2 | Do altered requests fail that check? | Control for Q1 |
| Q3 | Does an old request still verify later, and can another local app deliver it to the plugin? | G1, replay |
| Q4 | Does a cancel request carry a signature, and over what? | G2, cancellation |

**What it cannot answer.** Results describe one Windows build. They are not a promise from Microsoft,
and an update could change the behavior. A failed replay attempt does not prove replay is impossible.

### Why now

- As of 2026-12-30 there is no reply in the email thread (sent 2026-09-04 and 2026-09-11), and none is
  visible on [issue #431](https://github.com/microsoft/Windows-classic-samples/issues/431).
- Microsoft Learn describes `pbRequestSignature` only as "a pointer to the request signature buffer".
- The finalized v2 calls sign data chosen by the plugin, with the user-verification key. They do not
  define what Windows signs in a request, so they do not answer Q1 to Q4.
- The sample's RSA check changed from PKCS#1 to PSS padding in commit `434f600` (2026-09-02). The sample
  can change with no header change, which is the drift described in G3.

### What the sample does today

Read at commit `434f6002bdf9cf9829406c3ff2b33387982d6168`:

- It stores the signature verdict in `requestSignatureVerificationStatus`. **Nothing reads that field**,
  so running the unmodified sample shows no result either way.
- It decodes the request before checking the signature, and continues if the check fails.
- `CancelOperation` compares the transaction ID and never looks at the signature.
- The code has no caller check of its own. It passes no access list to `CoInitializeSecurity`, so
  Windows' COM defaults decide who can call it.
- It creates plaintext-exportable private keys and contains no call that deletes them.

It is suitable for observation only. Do not use it with a real account.

## 2. Approvals needed before anything runs

These rules remain in force while the T-026 exception is inactive.

- `tasks.md` (binding prohibition) bars plugin registration, request decoding and native Hello calls.
- `reports/operation-signature-gate-design.md` says no v1 verifier may be "inferred, reverse engineered,
  or implemented".

The owner approved A1 only. Each remaining approval is separate.

| ID | Approval |
| --- | --- |
| A1 | Approved 2026-12-30 UTC. Add the exception below to `tasks.md`, as a new task T-026 |
| A2 | Use one named test machine (section 3) |
| A3 | On that machine: install the build tools, turn on Developer Mode, install and register the sample |
| A4 | On that machine: download the pinned sample, its NuGet packages and two `cbor-lite` headers |

Conditional exception recorded in `tasks.md`. It takes effect only after A2 through A4 and security review.

> **Narrow T-026 exception:** On one named, non-production Windows machine, a modified copy of
> Microsoft's `PasskeyManager` sample at commit `434f600` may be built, installed and registered as a
> plugin, and may invoke Windows Hello after an explicit user gesture. It may record plugin requests and
> signatures from the loopback `experiments/hello-rp` page using synthetic accounts only. An offline
> script may test candidate signature constructions against those records. None of this code may be
> copied into `src/`, shipped, or treated as a verifier implementation. ADR-001's v2 ban applies.
> T-015 and T-019 remain open, and security review is required before the results are used.

## 3. Test machine

**Recommended: a disposable Windows 11 virtual machine** with a snapshot taken before setup. Reverting
the snapshot is the only cleanup that is certain to remove everything.

- Windows 11 24H2 or 25H2, retail channel, minor build 6725 or later (the sample's stated minimum).
- A virtual TPM, and a Windows Hello PIN on a throwaway local account. Confirm the PIN prompt works
  before going further. If it does not work in the VM, stop and choose another machine.
- No personal accounts, browser sync or real passkeys.

**Not recommended: the main laptop.** It was recorded on build 26320, which is outside the sample's
documented 26100 and 26200 lines, so results may not match what users run. The sample would also be
registered beside real passkeys.

## 4. Prepare

1. Record the Windows build, SDK version, `webauthn.dll` version and SHA-256, and browser versions.
2. Check out the sample at the full commit in section 1. Save its licence with the patch.
3. Download the two `cbor-lite` headers first and record their hashes. The project otherwise fetches
   them from an unpinned `master` branch during the build.
4. Fill in a new class ID and AAGUID, as the sample README requires.
5. Apply the recording patch (below) and have it reviewed before it is built.
6. Deploy from Visual Studio in Developer Mode. Do not install a test certificate.
7. Start `experiments/hello-rp` and use only the `http://localhost` address it prints.

### Recording patch

Add a recorder at the very start of `MakeCredential`, `GetAssertion` and `CancelOperation`, before any
decoding or waiting. Each record holds:

- time, method, process start ID, `transactionId`, `requestType`, and `hWnd`
- the raw request bytes (create and sign-in only) and the raw signature bytes
- the signing public key returned by `WebAuthNPluginGetOperationSigningPublicKey`
- the caller's process ID, program path and user, where Windows provides them

Save the public key returned at registration too. For user verification, record the response and its
public key; this gives T-007 evidence at no extra cost.

Add an **observe-only** build switch. With it on, every method records and then returns an error before
decoding, UI, Hello or key use. All replay tests use this build.

## 5. Test runs

Use Edge for every run, then repeat R1 and R2 once in Chrome.

| Run | Steps | Records |
| --- | --- | --- |
| R1 | Create 3 passkeys, restarting `hello-rp` before each | 3 creates |
| R2 | Sign in twice after each creation, before the restart | 6 sign-ins |
| R3 | Cancel from the browser while the plugin window waits: 3 creates, 3 sign-ins | 6 operations and any cancels |
| R4 | Reboot, create a new test passkey, sign in once | Key and format after reboot |
| R5 | Unregister, register again, create a new test passkey, sign in once | Key after re-registration |
| R6 | Switch to the observe-only build and run the replay tests | Section 7 |

If Windows does not offer the sample for the `localhost` page, stop. Do not switch to a public site
without a new approval.

## 6. Offline signature analysis (Q1, Q2, Q4)

An offline script reads the records and tests every candidate below. It uses the recorded public key,
and reads the key type from the key itself instead of assuming RSA.

**Candidate bytes, create and sign-in**

- C1: raw request bytes only. This is what the sample uses.
- C2: `transactionId` before or after the request
- C3: `requestType` before or after the request
- C4: both fields with the request, in each order
- C5: the whole structure's fixed fields with the request

**Candidate bytes, cancel**

- X1: `transactionId` as its 16 bytes in memory
- X2: `transactionId` as text, with and without braces, in upper and lower case, UTF-8 and UTF-16
- X3: the original operation's request bytes, alone and with `transactionId`
- X4: empty input

**Algorithms:** for RSA, PSS (salt 32) and PKCS#1; for elliptic curve, ECDSA. SHA-256 first, then
SHA-384 and SHA-512 only if nothing matches.

**Controls. The analysis is invalid unless all pass:**

1. A signature the script makes itself, with a temporary key, verifies.
2. For each real match, changing one bit at the start, middle or end of the bytes makes it fail.
3. Removing the last byte, or adding one, makes it fail.
4. The public key from a different registration makes it fail. Skip this if R5 shows the key is unchanged.
5. A second, independent implementation using Windows' own crypto gives the same verdicts.

**Also compare:** whether transaction IDs ever repeat; whether the key changes after reboot or
re-registration; and whether the SHA-256 of the browser's client data appears in the request bytes.
The last one shows whether each request carries the website's one-time challenge. It needs only a byte
search, not a request decoder.

## 7. Replay tests (Q3)

Run these only against the observe-only build, on the test machine, with records from section 5. A small
test program, running as the same user with normal rights, calls the plugin's COM class directly.

| Test | Delivered to the plugin | Question |
| --- | --- | --- |
| P1 | An exact old request | Can another app reach the plugin, and does the signature still verify? |
| P2 | An old request with a new `transactionId` | Is the ID protected? |
| P3 | An old request sent to the other method | Is the operation type protected? |
| P4 | An old request with one bit changed | Control: verification must fail |
| P5 | P1 again after a plugin restart, then after a reboot | Does anything expire? |
| P6 | An old cancel request, if R3 recorded one | Can a cancel be replayed? |

Record whether the call arrived, the signature verdict, and the caller details. If Windows blocks the
call, record the error. That shows only that this route was blocked.

If requests do carry the website's challenge, a replayed sign-in should be rejected by a website that
checks it properly. Replay could still trigger unwanted prompts, so it remains a finding.

## 8. Reading the results

| Result | Meaning | Next step |
| --- | --- | --- |
| C1 matches every create and sign-in, all controls pass | The sample's construction is right on this build | Propose T-015 criteria for owner risk acceptance and security review |
| Another candidate matches every record | The T-019 candidate is wrong | Correct the finding, then as above |
| Matches differ between records | The format is conditional | Stop. T-015 stays blocked |
| Nothing matches | Still unknown | Stop. Do not keep guessing beyond the list |
| P1 arrives and verifies | Signature checks alone do not stop replay | Design separate replay and caller checks, or accept the risk explicitly |
| P1 is blocked by Windows | Some protection exists on this route | Record it. Do not treat it as a guarantee |
| No cancel candidate matches, or cancels are unsigned | Cancels cannot be authenticated | Decide whether to treat cancel as an untrusted "stop" signal |

**No result closes T-019 or unblocks T-015 by itself.** T-019 requires a documented envelope, or a finding
that one cannot be obtained. Building on measured behavior instead needs an owner decision that changes
that rule, plus a way to detect drift after each Windows update.

## 9. Data handling and cleanup

- Raw records stay on the test machine and are never committed. They contain synthetic names, and the
  test program could replay them.
- The repository gets the patch, the scripts, versions, hashes, and pass/fail tables.
- Cleanup, in order: delete the test passkeys in the sample, unregister the plugin, uninstall the app,
  then **revert the snapshot**.
- Without a snapshot, also check for leftover keys whose names start with `contoso/`, the
  `HKCU\Software\Contoso\PasskeyManager` registry key, and the plugin entry in Windows passkey settings.

## 10. Stop conditions

Stop and report if any of these happens:

- a real account, real passkey or public website becomes involved
- the observe-only build shows a window or a Hello prompt
- the sample still appears in Windows passkey settings after it is unregistered
- a step would need a v2 or `EXPERIMENTAL_` call, a certificate install, or weaker Windows security
- a control in section 6 fails

A replay that succeeds end to end is not a stop condition, but it must be reported to the owner before any
public write-up. The owner then decides whether it goes to Microsoft privately.

## 11. Done when

- Q1 to Q4 each have an answer or an explicit "unknown", with the Windows build named.
- Every control passed and is listed.
- A security reviewer has checked the patch, the scripts and the conclusions.
- `reports/T-019-operation-signing-envelope-finding.md` is updated, and the test machine is cleaned up.

A1 alone does not authorize setup, downloads or testing.
