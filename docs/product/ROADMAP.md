# Roadmap

Maintained by the architect (see `ARCHITECT.md`). Owner edits welcome.

## Now (approved / building)

- Feature flags: Flipper with an owner-only `/flipper` (in place; see `docs/feature_flags.md`)
- #216 Show owners SumUp payments Meitheal has no record of: shipped dark (#219); flag `f216_unrecorded_sumup_payments` awaits rollout
- #232 Dashboard error for an approved member with no membership: shipped (#238)
- #233 Members see, change and cancel their own pending bookings: shipped dark (#239); flag `f233_member_bookings` awaits rollout
- #235 Space calendar as a readable list on phones: shipped dark (#240); flag `f235_calendar_phone_list` awaits rollout
- #251 Dependency security updates (all fixes are now in PR #250; waiting on the owner: proxy reboot #287, then a libvips step in `ci.yml`, then merge)
- #253 Editors see the sign-up queue, true pending counts and Decline on the dashboard (tier 2; PR #258 green except `scan_ruby`, waiting on #250)
- #269 Events page lists upcoming events first, with time and venue (tier 2, ships dark)
- #270 Next events on the home page on phones (tier 2, ships dark)
- #271 Editors set an event's venue; event page and receipt show it (tier 2, ships dark)
- #272 Ticket receipt only says "Payment confirmed" for paid tickets (tier 1)
  (#269–#272 are built as PRs #275–#278, green except `scan_ruby`; all wait on #250)
- #279 Saving a proposal draft or a profile deletes its existing attachments (tier 1, bug)
- #280 Members see their proposal's outcome after the deadline; dashboard links to it (tier 2, ships dark)
- #281 Deleting a funding opportunity can't wipe other members' proposals (tier 2, ships dark)
  (#279–#281 are built as PRs #284–#286, green except `scan_ruby`; all wait on #250)
- #289 Phone menu for visitors on every public page (tier 2, ships dark)
- #290 Page titles, language and link previews on public pages (tier 1)
- #291 Light, pausable video instead of the 6.8 MB home page GIF (tier 2, ships dark)
- #292 Screen-sized images on public pages (tier 1; needs #250)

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
- Link previews for artist profiles, once the owner says opted-in artists are happy with that (posts, projects and pages are in #290)
- Show a post's excerpt in the news list: the form promises it, the list doesn't show it
- `sitemap.xml` for published pages, posts and events (none today)
- Newsletter page waits on Brevo when its hourly cache is cold (p95 about 1 s in Sentry, small sample); refresh the list in a background job
- Let editors review submitted funding proposals (today `Admin::ProposalsController` is owner-only)
- Record who approved a sign-up, so editor approvals can be seen
- App runs in UTC (`config.time_zone` unset): from 28 Mar 2027 Irish summer time, event/booking times typed in are an hour off against the real clock (box office closing, ticket on-sale times). Fix needs `Europe/Dublin` plus a shift of stored future summer rows (tier 3; asked 2026-12-13)
- Tickets: pending checkouts don't hold seats, so the last seats can be sold twice; `complete` treats SumUp `PENDING` as failed and re-sends the confirmation on reload (tier 3; same family as #213/#214)
- Ticket confirmation email: add start time and venue (tier 3, changed email)
- Event structured data (schema.org `Event` JSON-LD) and an "Add to calendar" (.ics) link, after the time-zone fix so times are right
- Email a member when their proposal is approved or not approved (tier 3, new email; held back while 6 tier 3 items wait)
- Funding opportunities: hide expired ones behind a "Past opportunities" link once the list gets long; deadline-approaching reminders (tier 3, email)
- Proposal documents: size and type validation server-side (the form's `accept` is only a browser hint)
- README still describes a Mistral job that researches funding opportunities; ruby_llm was retired (`docs/DEPRECATED_TABLES.md`). Asked 2026-12-20

## Lens log

| Week of | Lens | Proposals |
|---|---|---|
| 2026-11-22 | 1. Membership and payments | #213, #214, #215, #216 |
| 2026-11-29 | 2. Member experience and mobile UX | #232, #233, #234, #235 |
| 2026-12-06 | 3. Admin and editor workflows | #253, #254, #255 |
| 2026-12-13 | 4. Events, tickets and the box office | #269, #270, #271, #272 |
| 2026-12-20 | 5. Funding opportunities and proposals | #279, #280, #281 |
| 2026-12-27 | 6. Communication and publishing | #289, #290, #291, #292 |
