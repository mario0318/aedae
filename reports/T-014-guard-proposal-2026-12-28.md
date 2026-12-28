# Close the remaining gaps in the contract guard

Date: 2026-12-28
Status: proposed. No protected file has been changed. It lands only through a pull request that the
human code owner approves.
Closes: all five findings of the 2026-12-28 T-014 review in `security-findings.md`.
Patch: `T-014-guard-proposal-2026-12-28.patch`, against `main` at `8e27e09`.

## What changes

1. **Project check: a list of what is allowed, not of what is refused.** The three pinned projects may use
   only the element and attribute names they use today, in exact case, plus the exact three `Microsoft.Cpp`
   imports and sources under `src/` and `tests/`. The SDK pin must be unconditional and come before the
   imports. Files that MSBuild reads by itself, such as `.vcxproj.user` and `Directory.Build.rsp`, are refused.
2. **New check after the build.** `build.ps1` now reads the compiler's own record of the files it opened
   (`CL.read.1.tlog`), before it runs anything it built. Every contract header must come from the hashed SDK
   folder, and the plugin must have opened all three. Every repository file that was compiled is also
   scanned for prohibited names, whatever its folder or extension.
3. **Wider source scan.** Source and build files are scanned in the whole repository except `external/`,
   `obj/`, `node_modules/`, `.git/` and `.vs/`. A repository copy of a contract header is refused.
4. **Manifest identifiers are enforced.** The AAGUID, CLSID and architecture must match the manifest.
5. **Tests for each rule.**

The patch changes `ContractCheck.psm1`, the guard tests, the verifier and `build.ps1`. The manifest and its
header hashes do not change.

## Evidence

[Run 52331900092](https://github.com/mario0318/aedae/actions/runs/52331900092) applied the patch in disposable
Windows checkouts with the pinned 7705 SDK. All three jobs passed.

| Check | Result |
| --- | --- |
| Full `build.ps1`, Debug and Release | pass, no warnings |
| Second Debug build with nothing changed | pass |
| `contract-locked-propagation.ps1`, `source-policy.ps1`, `Test-BuildWrapper.ps1` | pass |
| Verifier and guard tests in Windows PowerShell 5.1 | pass |

The same run attacked copies of the real plugin project. Each attack was built even when the guard had
refused it, to test the second check on its own.

| Attack | Before the build | After the build |
| --- | --- | --- |
| Unchanged project | accepted | accepted |
| Lower-case `includepath` or `additionalincludedirectories` | rejected | rejected |
| Import that climbs out of `VCTargetsPath` | rejected | rejected |
| `DirectoryBuildPropsPath`, `DirectoryBuildTargetsPath`, `ForceImportBeforeCppTargets` | rejected | rejected |
| `.vcxproj.user` or `Directory.Build.rsp` file | rejected | rejected |
| Quoted include of a header copy in `src/` | rejected | rejected |
| Prohibited name in an included `external/x.md` | accepted | rejected |

The current guard accepted all of these before the build except the header copy, which it refused only because
the copy contains `EXPERIMENTAL_` names ([run 52331341660](https://github.com/mario0318/aedae/actions/runs/52331341660),
where the patch had failed to apply).

To test the tests, 63 single changes were made to the patched module, each disabling or weakening one rule.
The guard tests failed for 62. The last one stops the scan from seeing hidden files, which this Linux run
could not test because the attribute exists only on Windows.

## Costs and limits

- A new setting, import or source folder in the three pinned projects will need a code-owner-approved change
  to the guard. That is the point, but it is a cost.
- `ForcedIncludeFiles` with another header name is refused before the build, but the build record does not
  flag it.
- The build record covers only projects whose intermediate files are inside the repository. A record left by
  an old build can fail the check; deleting `obj/` clears it.
- The guard still cannot see names built from pieces, lookups by ordinal, or prebuilt libraries.
- `build.ps1` calls the new check but is not in `CODEOWNERS`, so an ordinary change could remove the call.
  Adding `build.ps1` there is worth deciding separately; it is not in this patch.

## To apply

1. On a new branch from `main`, run `git apply reports/T-014-guard-proposal-2026-12-28.patch`.
2. Open a pull request for the code owner to approve, and wait for both pinned contract build jobs.
3. Record the new hashes in `tasks.md`. With CRLF line endings, as checked out on Windows, they are:

```text
02D141FD49CC67E365B166230D2BB9B4C6E67C3CE033F642145CC1E01B282A33  scripts/ContractCheck.psm1
C8A804D7428C1CA7F3F7493E60753A697504267C7F440E8669F941E7359A7028  scripts/test-webauthnplugin-contract-guard.ps1
331B9954957B552E69A2F774B586B6D3C1BD984B923209F470CD6BA98343D91C  scripts/verify-webauthnplugin-contract.ps1
8870E07A06616B1BF33CE96567E9C0AD93DAF29374E2E705854944D0F8AD52BA  scripts/build.ps1
```

4. Someone other than the author of this patch then reviews those hashes to close T-014. The Claude session
   that wrote this patch also wrote the review it answers, so it cannot do that.
