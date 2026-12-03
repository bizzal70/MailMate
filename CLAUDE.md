# MailMate

Mail window for WoW Forever (1.60.x, Retail API; never Classic's). Started 2026-12-02 at the user's request: AuctionMate 1.0's treatment for the mailbox, with every mail feature of AltGlance (Send materials, bank alt, items in the mail, planned materials) and JunkMate (for your alts). Name is a working name. **Test builds only: no `v*` tag and no CurseForge until the user says it is ready.**

- No local `.git` in Projects; throwaway clones. `python tests/run.py` (lupa).
- `Core` settings/look, `Chars` characters and what waits in their mail, `Materials` kinds/kept/offers, `Mail` engine (read, take, send, Quick send run), `House` the window shell (from AuctionMate), `HouseInbox/Send/Quick/Alts` the tabs, `Debug` the test recorder (blots other players' names, never letters).
- The game's MailFrame stays open, scaled to nothing. Never hook it, call it or type into its boxes (its controller steps get blocked: AltGlance, 2026-11-18). Sends go through the global `SendMail`, so AltGlance's count still sees them.
- Same realm (server number in the GUID) and faction only, full names only.
- JunkMate gives its list through `JunkMate_MailForAlts()`. AltGlance is read from `AltGlanceDB`.
- C.O.D., gold, send back, delete and first mail to a stranger take two presses. Take everything skips C.O.D. and Blizzard mail.
