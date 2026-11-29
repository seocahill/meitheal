# Roadmap

Maintained by the architect (see `ARCHITECT.md`). Owner edits welcome.

## Now (approved / building)

- Feature flags: Flipper with an owner-only `/flipper` (in place; see `docs/feature_flags.md`)
- #216 Show owners SumUp payments Meitheal has no record of: shipped dark (#219); flag `f216_unrecorded_sumup_payments` awaits rollout
- #232 Dashboard error for an approved member with no membership (tier 1, builder)
- #233 Members see, change and cancel their own pending bookings (tier 2, ships dark)
- #235 Space calendar as a readable list on phones (tier 2, ships dark)

## Next (proposed, awaiting decision)

- #213 Make payment completion idempotent (tier 3; re-opening the link renews again)
- #214 Settle SumUp checkouts server-side, stop deleting pending payments (tier 3)
- #215 Renewal reminder emails before the 31 December expiry (tier 3; folds in part of #70)
- #234 Email the booker when their booking is confirmed or declined (tier 3)

## Later (ideas not yet worth a proposal)

- Booking debt reminders and matching incoming bank payments to bookings (rest of owner backlog #70)
- Booking collision resolution by asking the existing booker to share (owner backlog #69)
- Emailed receipts for membership payments
- A member editing a confirmed booking keeps it confirmed; decide whether changes send it back to pending (asked in the 2026-11-29 digest)
- Open Graph link previews for posts and artist profiles (helper from #231 is reusable)

## Lens log

| Week of | Lens | Proposals |
|---|---|---|
| 2026-11-22 | 1. Membership and payments | #213, #214, #215, #216 |
| 2026-11-29 | 2. Member experience and mobile UX | #232, #233, #234, #235 |
