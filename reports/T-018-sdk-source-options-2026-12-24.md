# T-018 SDK source options, and what they mean for ADR-001

Date: 2026-12-24
Status: the owner chose option A. It works in CI, see "Result of option A". No protected file was changed.

## Short version

An immutable copy of the pinned headers does exist. Microsoft's signed NuGet package
`Microsoft.Windows.SDK.CPP` 10.0.26100.7705 contains all three files, and their SHA-256 values equal
the manifest. The September investigation tested 10.0.26100.1882 and 10.0.26100.7627, not this one.

Recommendation: use that package in CI now, which needs no contract change. Treat moving to a newer
SDK as a separate, reviewed step, and reopen ADR-001 as part of it. Neither step unblocks T-015,
because T-019 is still unanswered.

## What the evidence shows

The local SDK reports build 7705. The hosted `windows-2025` image currently lists build 9457.

| Header | 7705 (pinned) | 8249 | 9457 and 28000.3231 |
| --- | --- | --- | --- |
| `webauthn.h` | `FB575592CE15` | `FB575592CE15` | `9D94BB2526AB` |
| `webauthnplugin.h` | `8B8897A5FE7D` | `91E7218EA4BD` | `91E7218EA4BD` |
| `pluginauthenticator.h` | `3B5C60E4972A` | `3B5C60E4972A` | `C78F5B0482DC` |

`91E7218...` is the hash that made the hosted jobs fail. Comparing 7705 with 9457:

- `webauthnplugin.h` drops every `EXPERIMENTAL_` prefix. Ignoring the prefix, a line comparison
  found no added or removed declarations.
- `webauthn.h` adds three ML-DSA algorithm constants.
- `pluginauthenticator.h` marks the response buffer `[unique]`, which means it may be null. It is a
  comment in the C header, but it describes the COM contract and needs review.

Microsoft's release notes list the three v2 functions and their structures as graduated to stable.
Its header repository says they are available from OS builds 26100.8524 and 26200.8524 (KB5089573).
On this laptop (build 26320), `webauthn.dll` exports the v2 functions without the prefix and does
not export the prefixed v2 names. The prefixed v2 names in our pinned header therefore do not
resolve here.

## Options

### A. Use the 7705 NuGet package in CI (recommended now)

The bytes match the approved contract, package versions on NuGet are immutable, and no protected
file changes. Results from CI and this laptop would describe the same headers.

The verifier reads the standard Windows Kits folder, and the merged T-014 guard rejects project-file
redirects. CI would need to put the package's files into that folder on the disposable runner before
running `scripts/build.ps1`, after checking the package hash. Overlaying
only three headers would mix SDK builds, so the package's matching files should be used together.

Cost: one CI pull request, a download of about 160 MB for headers and 53 MB for x64 libraries, and
a pin that ages.

### B. Re-pin to a newer SDK

This matches the hosted image today and moves off names that current Windows does not export. It is a
contract change: new hashes in the manifest, a new required-symbol list in `ContractCheck.psm1`, new
negative tests, and a review of the three differences above. All of that is in protected files.

It does not make CI immutable by itself. The image will move again, so B still needs a pinned
package, as in A. The 26100 line is the smaller step. The 28000 line has the same three headers but
would also change the SDK version in every project.

### C. Self-hosted runner

Do not use while the repository is public. A pull request from a fork could run code on the machine.

### D. SDK ISO or installer

Would work if a 7705 download is available, but that was not checked. It is heavier than A and has
no advantage now that the package matches.

## Result of option A

[Run 51553985517](https://github.com/mario0318/aedae/actions/runs/51553985517) at `f11bae0` passed.
Debug and Release each ran the contract verifier, its negative tests, the full solution build with 0
warnings, and every test, with 396 PASS lines. That is the same count as the local builds. The
foreign-owner fixture is still unavailable on the runner (Win32 1307), as it is locally.

`scripts/install-pinned-sdk.ps1` does the swap and refuses to run outside a GitHub-hosted runner. It
needed three things this comparison had not foreseen:

- `windows-2025` now ships only VS 2026, so the contract job runs on `windows-2022`, which still has
  VS 2022 and v143. That image will be retired eventually.
- The package ships contract metadata flat. The script rebuilds the installed layout from the SDK's
  own manifests. On a scratch copy, all 93 files matched the local 7705 install.
- The package has no `cppwinrt.exe`, and the image's copy is too new for the 7705 headers. A third
  pinned package, `Microsoft.Windows.CppWinRT` 2.0.250303.1, supplies the matching version.

The compiler and any SDK tools missing from the packages still come from the hosted image, so the SDK
headers and libraries are fixed but the whole toolchain is not.

## What this means for ADR-001

ADR-001 lists as a revisit trigger that the v2 APIs ship without the prefix **in a pinned SDK**.
They have shipped, but our pin still has the prefix, so the trigger is met when B happens. The owner
can reopen it sooner.

- **Rationale 1 no longer holds.** Microsoft has removed the prefix, so "the vendor may change this
  without notice" is no longer the reason to refuse.
- **Rationale 2 still holds.** The v2 verification request signs a caller-supplied buffer without
  hashing it. That risk is in the design, not the name.
- **The need is still unproven.** T-019 found that stable v1 already returns a user-verification
  signature over the request, though that comes from Microsoft's sample and is not documented.
- **v2 does not define the operation-signing envelope.** T-015 and T-019 stay blocked either way.
- **v2 raises the minimum Windows build** to 26100.8524 or 26200.8524.

Suggested outcome: keep v2 not adopted, and replace the "experimental" reason with the
buffer-signing risk, the lack of need and the OS floor.

### The ban needs new wording in the guard

The source scan looks for the text `EXPERIMENTAL_`. After a re-pin, code could call
`WebAuthNPluginPerformUserVerification2` and pass that scan. Part of this gap exists today: a runtime
lookup of the unprefixed name passes the scan, and this version of Windows exports it. No such
reference exists in `src/`, `build/` or `tests/` now. If v2 stays banned, the scan should reject the
three v2 names directly. This is a protected-file change.

## Suggested order

1. Merge the option A pull request, which closes the SDK-source part of T-018.
2. Extend the source scan to the three unprefixed v2 names.
3. Prepare B with a contract review and an ADR-001 amendment in the same decision.
4. Keep the T-019 clarification with Microsoft as the critical path for the protocol lane.

## Limits of this check

Header hashes were first computed from files read out of the NuGet packages by byte range. CI now
checks each full package against the SHA-512 that nuget.org publishes. Package signatures were not
checked separately. The
comparison covers three headers, not the rest of the SDK. The hosted image moves, and its build
number comes from the published image inventory.

## Sources

- [Windows SDK release notes](https://learn.microsoft.com/en-us/windows/apps/windows-sdk/release-notes)
- [microsoft/webauthn at `ef82c15712`](https://github.com/microsoft/webauthn/tree/ef82c15712)
- [Microsoft.Windows.SDK.CPP 10.0.26100.7705](https://www.nuget.org/packages/Microsoft.Windows.SDK.CPP/10.0.26100.7705)
- [Hosted Windows 2025 image inventory](https://github.com/actions/runner-images/blob/main/images/windows/Windows2025-Readme.md)
- `ADR-001-experimental-v2-apis.md`, `T-019-operation-signing-envelope-finding.md`,
  `T-018-immutable-sdk-source-investigation-2026-09-28.md`
