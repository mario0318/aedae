# Continuation: moving from the cloud session to the Windows machine

Date: 2026-12-24
Branch: `ce/gallant-meitner-1u2ott`, [PR #10](https://github.com/mario0318/aedae/pull/10)

## Why local

The Windows machine has the reviewed SDK headers. No cloud or hosted runner does, so the full
`scripts/build.ps1` run and the new guard tests can only be proven there.

## Owner authorization

On 2026-12-24 the owner wrote "approve i say to anything that will make this move forward" and asked
not to be handed steps that an agent can do with that approval. This followed a list that named the
T-014 patch, the T-018 SDK source, closing PR #3, and branch protection.

A combined command that merged PR #10, closed PR #3 and edited two protected contract files was then
blocked by the cloud session's permission check. None of it ran.

## State

- PR #10 is open and not merged. PR #3 is open.
- No protected contract file has been changed. The proposed change, with negative tests, is the diff
  in `T-014-contract-guard-proposal-2026-12-24.md`.
- `main` requires zero approvals and no last-push approval. Restoring one approval would block every
  merge while there is a single GitHub identity, so decide this together with how merges are done.

## Next steps

1. Use a separate clone or worktree if the existing checkout has uncommitted work. Do not discard it.
2. Confirm the baseline: `scripts/build.ps1` in Debug and Release on the unpatched branch.
3. Merge PR #10 and close PR #3.
4. On a new branch, apply the proposal diff. Run `scripts/build.ps1` in both configurations,
   `tests/contract-locked-propagation.ps1` and `tests/source-policy.ps1`. Record the new hashes.
5. Open that change as its own pull request, naming the protected files and the authorization above.
6. Decide the T-018 SDK source.

## Things learned

- **Do not use a self-hosted runner for T-018 while the repository is public.** Pull requests from
  forks could run code on that machine. This replaces the earlier recommendation in the session.
- **Microsoft has stabilized the v2 plugin APIs in the newer `10.0.26100.0` headers.** The hosted
  `webauthnplugin.h` declares `WebAuthNPluginAddAuthenticator2` and
  `WebAuthNPluginPerformUserVerification2` without the `EXPERIMENTAL_` prefix, and also declares
  `WebAuthNPluginUpdateAuthenticatorDetails2`. The names come from the CI log at `1e5341e`.
  This is the T-018 MED-02 case. ADR-001 should be revisited, and re-pinning needs a real contract
  review rather than new hashes. It does not by itself answer T-019 or permit protocol work.
- For the same reason, a full hosted build with substituted hashes fails at the symbol check.
- The T-014 packet's hashes are for CRLF files. An LF checkout gives different values.
- The hosted runner also hits the Win32 1307 foreign-owner fixture limit.
- `tests/source-policy.ps1` contains prohibited names on purpose, so a wider scan must skip `.ps1`.
