# ADR-001 amendment draft: v2 plugin APIs after they left experimental

- Status: **ACCEPTED** by the human owner on 2026-12-24 and applied to `ADR-001-experimental-v2-apis.md`.
  Kept as the record of the reasoning.
- Date: 2026-12-24
- Amends: `ADR-001-experimental-v2-apis.md`
- Related: T-014, T-015, T-018, T-019, `T-018-sdk-source-options-2026-12-24.md`

## Why amend it now

ADR-001 bans "an `EXPERIMENTAL_`-prefixed symbol". Microsoft has since removed that prefix and lists
the three v2 functions as stable. Read literally, the ban no longer covers the names that current
Windows exports, and its first reason has expired.

Revisit trigger 2 is not met yet. It needs the unprefixed APIs in a **pinned** SDK, and the project is
pinned to 7705, which still has the prefix. The owner can amend the ADR without waiting for it.

## Proposed decision

Replace the first paragraph of the Decision with:

> **The WebAuthn plugin v2 APIs are not adopted, with or without the `EXPERIMENTAL_` prefix.** This
> covers `WebAuthNPluginAddAuthenticator2`, `WebAuthNPluginPerformUserVerification2`,
> `WebAuthNPluginUpdateAuthenticatorDetails2` and their option structures. No task may reference,
> link, probe, look up at run time, or conditionally compile against them. Any other
> `EXPERIMENTAL_`-prefixed symbol remains prohibited.

The paused protocol lane, the local lane and the refusal to weaken the signature gate are unchanged.

## Proposed rationale

Replace rationale 1 with:

> 1. **v2 does not solve the problem.** It does not define the byte sequence the platform signs for an
>    operation request, so T-015 stays blocked whether or not v2 is adopted. This does not depend on
>    whether Microsoft calls the API stable.

Rationale 2 keeps its substance. The unhashed caller-supplied buffer is part of the v2 design, and
comparing the 7705 and 9457 headers showed only the prefix changing in `webauthnplugin.h`. Rationale 3
and 4 are unchanged.

Add:

> 5. **There is no demonstrated need.** T-019 found that stable v1 user verification already returns a
>    signature over the request. That is observed in Microsoft's sample, not documented, so it is a
>    reason not to adopt v2 rather than something to build on.
>
> 6. **v2 raises the minimum Windows version.** Microsoft lists it from builds 26100.8524 and
>    26200.8524.

## Proposed revisit triggers

Keep triggers 1 and 3. Replace trigger 2, which would otherwise fire on the next SDK re-pin with
nothing about the risk having changed:

> 2. A specific requirement cannot be met with stable v1, **and** a security review closes the
>    unhashed-buffer finding in `contract-security-review.md`.

This loosens one thing: re-pinning the SDK would no longer reopen this ADR by itself. The re-pin still
needs its own contract review under T-014. If the owner prefers the extra stop, keep trigger 2 as is.

## If accepted

1. Add the amendment to `ADR-001-experimental-v2-apis.md` with the date and decider.
2. Apply the guard change in `T-018-v2-name-guard-proposal-2026-12-24.md`, so the wider ban is checked.
3. Update the `tasks.md` lines that describe the ban by its prefix.

Until step 2 is applied, the wider ban is only written down, not enforced.
