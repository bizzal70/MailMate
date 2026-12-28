# MailMate

Mail window for WoW Forever (1.60.x, Retail API; never Classic's). Started 2026-12-02 at the user's request: AuctionMate 1.0's treatment for the mailbox, with every mail feature of AltGlance (Send materials, bank alt, items in the mail, planned materials) and JunkMate (for your alts). The test recorder (Debug.lua, tools/state.py) is on the branch `test-recorder`; `tests/run.py` fails when any of it is here. A `v*` tag uploads to CurseForge.

- No local `.git` in Projects; throwaway clones. `python tests/run.py` (lupa).
- `Core` settings/look, `Chars` characters and what waits in their mail, `Materials` kinds/kept/offers, `Mail` engine (read, take, send, Quick send run), `House` the window shell (from AuctionMate), `HouseInbox/Send/Quick/Alts` the tabs.
- The game's MailFrame stays open, scaled to nothing. Never hook it, call it or type into its boxes (its controller steps get blocked: AltGlance, 2026-11-18). Sends go through the global `SendMail`, so AltGlance's count still sees them.
- Same realm (server number in the GUID) and faction only, full names only.
- JunkMate gives its list through `JunkMate_MailForAlts()`. AltGlance is read from `AltGlanceDB`.
- C.O.D., gold, send back, delete and first mail to a stranger take two presses. Take everything skips C.O.D. and Blizzard mail.
- Deleted characters (1.4.0): `Roster.lua` is the same file as AltGlance's (see its CLAUDE.md). `ns.CheckAccount` (10 s after login, and at the mailbox) sets `db.absent[key]`; `Gone()` in Chars.lua hides them everywhere.
