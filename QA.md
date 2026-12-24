# Our Home: pre-launch QA

**Date:** 24 Dec 2026 · **Build:** live on GitHub Pages · **Stack:** single-page web app with Supabase (auth, database, storage, live sync)

**Core journeys that can't break:**
1. Sign up, start a home, invite a partner, partner moves in.
2. Add a memory with photos, and both phones see it.
3. Add a plan, and tick off a list item, live on both phones.

## Automated pass (Playwright + axe-core, against the real Supabase project)

| Area | Result |
|---|---|
| Layout at 320, 375, 390, 430, 768, 1280 px and phone landscape | No sideways scroll, nothing off-screen |
| Accessibility scan (WCAG 2.1 AA + best practice), 9 screens, light and dark | 0 violations |
| Tap targets | All controls ≥ 44 × 44 px |
| Keyboard | Logical tab order, visible focus ring everywhere, sheets trap focus, Escape closes |
| Sign up / sign in validation | Bad email, short password, existing email, wrong password: each gets a clear message |
| Back button | Closes sheets and the photo viewer; from a tab goes Home first; after sign-out shows no data |
| Expired sign-in | Mid-use: sent to sign-in with a message. On opening: sign-in screen, not a broken page |
| Offline | Opens from the saved copy; a failed add shows a message and puts your text back |
| Slow 3G | Placeholder screen at 1.2 s, sign-in usable at 7 s (locally, uncompressed) |
| Performance | Reopen to Home in about 40 ms; 10 MB memory after 160 tab switches (no leak) |
| Photos | Non-photo files refused; unreadable photos refused at pick; at most 4; double-tap saves once |
| Invite link | Opens the invite sign-up; ignored safely if you already have a home |
| Text safety | HTML typed into any field shows as text and never runs |
| Data boundaries (stranger account) | Reads 0 rows in all 7 tables; can't add, delete, download or upload photos, make photo links, or join a full home |
| Data boundaries (partner) | Can't rename you, move homes, change the invite code, or edit your note. A second home is refused; over-long text, invalid types and a fifth photo are refused by the database |

## Fixed during this pass
- Orange button and link contrast (4.3:1 → 5.3:1) and the pink "years ago" text.
- Date chips, chore chips, Add your note, Show password, Sign out and Shake the jar enlarged to 44 px.
- The photo strip in the viewer is now reachable by keyboard and screen readers.
- Back button between tabs now goes Home instead of leaving the app.
- Expired sign-in mid-use now goes to sign-in, instead of erroring and crashing.
- A damaged photo was being uploaded; it is now refused when picked.
- Phone landscape: the room stays on screen, and long "years ago" captions are clamped to 2 lines.
- Copy: "That email doesn't look right" for a mistyped email; the same "years ago today" wording on Home and Memories.

## Calendar update (same day)
Plans became a shared **Calendar** (plans and memories on one month view), connected to Memories and the date jar. 24 extra checks pass, covering adding, editing, ticking, "Save as memory", jumping between a memory and its day, the jar's "Plan it", month navigation, back button, Undo, and partner sync. The accessibility scan stays at 0 violations, including the plan sheet and jar.

## Calendar best-practice pass
One agenda instead of two overlapping lists. Today is a filled circle and the day you pick is a ring, so they can't be confused. Plans, done plans and memories have different shapes (dot, hollow dot, heart), not just colours. The month always shows 6 weeks, so it never jumps in height. Rows say who added them. 27 Calendar checks and 43 functional checks pass; the accessibility scan finds 0 problems in light and dark.

## Calendar UX principles pass
Applied: Month/Week views, natural-language entry ("dinner tomorrow at 7pm") with a preview and "Keep my words", hold-and-drag to reschedule with Undo, clash warning before saving, a "past day" suggestion to save as a memory, "New" tags plus a tab badge for your partner's plans, and arrow-key navigation. Skipped on purpose: RSVP/tickets, time zones (one shared place), repeating events and travel times. 23 new checks pass, including a real touch hold-and-drag. Earlier suites still pass; accessibility 0 problems.

## Repeating plans
Weekly, every 2 weeks, monthly and yearly, with "only this date / this and later / all dates" for edits and deletes. 16 checks pass on the live database with two accounts (3 runs), plus unit tests for month-end, Feb 29, end dates and daylight saving. Earlier Calendar suites still pass.

## Not applicable
Push notifications, native permissions (location, contacts), app store links, and analytics: the app has none of these. Photos use the phone's own picker, which needs no permission. No data is sent anywhere except your own Supabase project.

## Still to do by hand (needs your real phones)
A 10-minute uncoached check, each on your own phone. Don't help each other.

1. Open the link and add it to your Home Screen (iPhone: Share, then Add to Home Screen).
2. With **VoiceOver** (iPhone) or **TalkBack** (Android) on, add a grocery item and tick it off.
3. Set your phone's text size to the largest and check that nothing overlaps.
4. Add a memory from your camera roll with 2 or more photos. Is the date right?
5. Each write a note on it, and check that you see each other's.
6. Turn on Airplane mode, open the app, then turn it off again.
7. Open the date jar from Calendar, shake it, tap **Plan it** and add it for the weekend. Tick it done and save it as a memory.

**Pass if:** both of you finish all 7 without asking for help, and nothing shows the other person's data wrongly. Any privacy or data-loss problem blocks launch.

## Sign-off
- **Owners:** Jess (app owner, Supabase admin) and partner (tester)
- **Scope:** Memories (photos, notes, dates), Plans and date jar, Home list, room and cats
- **Known limits:** some iPhones strip a photo's date when it is shared to a website (the date then stays as today, and you can edit it)
- **Before launch:** remove the test accounts, and turn off "Allow new users to sign up" once both of you have joined

## Calendar ↔ Memories: photo calendar and plans that become memories

- Days with a memory show its first photo in the month/week grid, date on a small badge; today keeps its colour; the selected photo day gets a ring around the whole cell.
- A done plan (dated today or earlier) shows "＋ Photos"; the "Done 🎉" toast offers "Add photos". Both open a new memory with the plan's title and day filled in, linked to the plan (`memories.plan_id`, setup.sql section 10).
- On that day the plan and its memory show as one item ("From your plan"); the plan dot disappears from the grid; tapping opens the memory. Deleting the memory brings the plan back as a done plan. Deleting the plan keeps the memory.
- Without section 10 run, the photo calendar still works and "＋ Photos" stays hidden; nothing breaks.
- Tested against the real database after section 10: merge 6/6 three runs in a row, cal 27, cal3 23, rep 16, func 43, axe 0.
- Fixed: a refresh from the server that was already loading when you ticked a plan could undo the tick on screen for ~2 s. Refreshes now wait for your own saves and reload if you changed something meanwhile.
