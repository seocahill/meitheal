# Roadmap

Maintained by the architect (see `ARCHITECT.md`). Owner edits welcome.

## Now (approved / building)

- Feature flags: Flipper with an owner-only `/flipper` (in place; see `docs/feature_flags.md`)
- #216 Show owners SumUp payments Meitheal has no record of: shipped dark (#219); flag `f216_unrecorded_sumup_payments` awaits rollout
- #232 Dashboard error for an approved member with no membership: shipped (#238)
- #233 Members see, change and cancel their own pending bookings: shipped dark (#239); flag `f233_member_bookings` awaits rollout
- #235 Space calendar as a readable list on phones: shipped dark (#240); flag `f235_calendar_phone_list` awaits rollout
- #251 Dependency security updates (building; blocked on #250 needing a libvips step in CI, owner)
- #253 Editors see the sign-up queue, true pending counts and Decline on the dashboard (tier 2, ships dark)

## Next (proposed, awaiting decision)

- #213 Make payment completion idempotent (tier 3; re-opening the link renews again)
- #214 Settle SumUp checkouts server-side, stop deleting pending payments (tier 3)
- #215 Renewal reminder emails before the 31 December expiry (tier 3; folds in part of #70)
- #234 Email the booker when their booking is confirmed or declined (tier 3)
- #254 Settle membership renewals from a bank statement line, as bookings can (tier 3)
- #255 Calendar "Mark as Paid" records no payment; use the Record payment form (tier 3)

## Later (ideas not yet worth a proposal)

- Booking debt reminders (rest of owner backlog #70)
- Booking collision resolution by asking the existing booker to share (owner backlog #69)
- Emailed receipts for membership payments
- A member editing a confirmed booking keeps it confirmed; decide whether changes send it back to pending (asked 2026-11-29)
- Open Graph link previews for posts and artist profiles (helper from #231 is reusable)
- Let editors review submitted funding proposals (today `Admin::ProposalsController` is owner-only)
- Record who approved a sign-up, so editor approvals can be seen

## Lens log

| Week of | Lens | Proposals |
|---|---|---|
| 2026-11-22 | 1. Membership and payments | #213, #214, #215, #216 |
| 2026-11-29 | 2. Member experience and mobile UX | #232, #233, #234, #235 |
| 2026-12-06 | 3. Admin and editor workflows | #253, #254, #255 |
