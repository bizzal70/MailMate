# Changelog

## 1.6.5

- **The name in the To box shows in its class color** when it's one of your characters, as it already does in the lists. Anyone else's name stays white.

## 1.6.4

- **Fixed: the controller's yellow arrow could float outside the window** when a list was scrolled with the mouse wheel or the scroll bar. The cursor now moves along to the nearest line you can see.

## 1.6.3

- **With a controller and no mail, the cursor starts on Quick send,** not on X, where one press left the mailbox.
- Letters with nothing in them: the cursor goes to the first one when they arrive.
- **Easier to find in the game's addon list:** it now sits under one heading with the other addons, Bizzal's Forever Toolkit.

## 1.6.2

- **Fixed: with a controller connected, the chat box could lose the keyboard while you were typing,** and your next keys opened windows instead. The check that frees a stuck controller now waits until you are done typing. Thanks to kakaum for the detailed report.
- **Your controller's own button names everywhere:** PlayStation and Nintendo controllers get their own button names in X's texts.

## 1.6.1

- **Quick send leaves alone what you keep.** Items with JunkMate's padlock are never in the list to send; they show under "Kept in your bags". You can still mail one yourself on the Send tab.
- **It opens on what your other characters need,** when JunkMate knows, one character at a time. Once that is sent, the next one comes up. After the last one, nothing else goes until you pick it, so one press too many sends nothing.
- **Sending by kind no longer takes what another character needs.** Those lines say who they are for and stay behind; press one to send it anyway. Your bank alt still gets everything.
- The list of your characters has room for the profession and the number of stacks.
- American spelling throughout.

## 1.6.0

- **Gear you bought for another character is ready to mail.** With AuctionMate 1.19.0, buy something for one of your other characters on its Upgrades tab, take it out of your mail, and Quick send opens with it: one press sends it to them.
- **Deleted characters go by themselves on small accounts too.** With only one or two other characters, a deleted one used to stay until you removed it by hand. Now it goes the next day you play, once the addon has seen it on your account.
- **Nothing is kept of a deleted character.** They used to be hidden with their record kept; now it is erased.

## 1.5.0

- **Tips for new players, one at a time.** The first time you use the mail window, a short tip along the bottom says what to do on the page you're on, with a gold frame around the button it means. "Got it" (X on a controller) shows the next one, and each tip comes only once. Tips have their own space, so nothing is covered.
- **Tips button** at the top of the window: see a page's tips again, or press it while one shows to stop them. If you already had the addon, tips stay away until you press it.

## 1.4.1

- **The strip along the bottom is always there with a controller.** It says what the cursor is on. It used to go away when the window sat at the side of the screen. X still shows the whole tooltip, beside the window when there's room.

## 1.4.0

- **What a thing is, always in sight.** With a controller and no room beside the window for a tooltip, as on a handheld, the window has a strip along the bottom that says what the cursor is on: an item in the game's own words, or what a button does. Nothing to press and nothing covered. With room beside the window, the tooltip sits there. **X Details** opens an item's whole tooltip, with what your other addons add to it; X again puts it away.
- **Your characters say who they are.** With the cursor on one of your characters (Your characters, Choose who, Quick send) you see level and class, gold, where and when you last played them, free bag space and professions. Most of it comes from the AltGlance addon.
- **The game's "Equipped" tooltip no longer lies on top of the window** unless you hold Shift or asked for details with X.
- **Choose who only lists characters you still have.** MailMate now compares your characters with the ones the game says are on your account, so a deleted one leaves Choose who, Quick send, the bank alt and Your characters by itself. Remove is still there to do it by hand.
- A character you deleted and made again under the same name is listed once.
- New file: needs a full restart of the game (not just /reload).
- **With a controller, the hints at the bottom of the window say what each button does right now,** and change as you move. The pictures match your controller: Cross and Circle on PlayStation, A and B on Xbox, Nintendo's own letters.

## 1.3.0

- **Deleted characters are gone from Choose who.** A character removed in AltGlance or JunkMate also leaves MailMate: your characters, Quick send, the bank alt and "Sent to before".
- New Remove button on the Your characters tab, for a character you deleted. The game doesn't tell addons when you delete one. Log in to them once to bring them back.

## 1.2.3

- Quick send keeps gear your SecondOpinion plan wants you to wear. It was offered with the gear to disenchant.

## 1.2.2

- Your crafting plan (Quick send): sends only the stacks needed to cover what's short. It sent every stack you had: 50 Chunk of Boar Meat for a recipe needing 1. Whole stacks only, so a little extra can still go.
- A row's tooltip keeps up with its row: after the list changed, the old item's tooltip stayed over the new one.
- Choose who no longer lists the character you're playing.

## 1.2.1

- Chat lines now start with the suite's gold-brown name color, the same as the rest of Bizzal's Forever addons.
- The Options window's ticks and outlines use the suite's gold-brown, like the other addons' Options.
- Under the hood: a chat line given a number or nothing no longer causes a Lua error.
- Under the hood: README refreshed: how to pick your bank alt (Make bank alt, or the Bank alt row in the options); "More from this author" list refreshed.
- Under the hood: when something inside the addon goes wrong, the error log keeps every answer the code was giving back (a function returning a gap, like 1, nil, 3, lost the 3).

## 1.2.0

- **The bank alt row in Options works.** It looked like a button but did nothing. Now each press picks the next of your characters on this realm and faction, then "none", then round again, without going to the mailbox.
- **Lighter during Take everything:** each step looks at your mailbox once instead of three times, and only reads the chosen mail in full. With a full inbox that is far less work for the game while it takes.

## 1.1.0

- **One on/off switch.** "MailMate on" and "MailMate's own mail window" did the same thing, so unticking either looked broken. They're one option now, and `/mailmate on`, `/mailmate off` and `/mailmate window` all use it. If you had either one off, MailMate stays off.
- **The option applies at once:** ticking or unticking it with the mailbox open swaps the windows right away, like the slash commands.
- **Says why it steps aside.** With Postal, TradeSkillMaster or BetterMailbox installed, the first mailbox visit each session says in chat that MailMate is leaving the mail window to them.
- `/mailmate errors` is in the help list.

## 1.0.6

- **The controller cursor does less in the background:** it only looks the window over while a controller is in use, and once a second (not four times) while it stays on one button.
- **The controller recorder only notes things while a controller is in use.**

## 1.0.5

- **Lighter during Take all:** MailMate reads your mailbox once things settle (or as it closes), not again after every single take.
- Errors from other addons cost less: MailMate only looks closer when an error could be its own, and not again for the same error repeating.

## 1.0.4

- **No controller notes in chat, ever.** The test switch (/padlog) is gone, so the controller lines can't fill your chat any more, even if you had turned them on while testing. The record is still kept quietly in the saved data. Chat only speaks up if the controller really is stuck, to say how to free it.

## 1.0.3

- **No controller notes in chat.** The controller record is still kept quietly in the saved data, so a stuck controller can be tracked down. Type **/padlog on** to see the notes in chat as well, and **/padlog off** to hide them again.

## 1.0.2

- **Controller record, for testing:** while you test, the chat shows what the controller is doing: each button layer the game turns on or off and which code asked for it, the ring menu opening and closing, and this window taking the controller and letting it go. Every line is also kept in the saved data, and anything left stuck is saved with the lines before it. Type **/padlog off** to stop the chat lines (they are still kept) and **/padlog on** to see them again. TalentMate, MailMate, AuctionMate and BagMate all keep the record, and only one of them writes to chat.

## 1.0.1

- **Closed in a fight:** the game is told the window has gone as soon as the fight is over, which frees the controller's buttons and the X prompt (before, the screen had to be tapped).
- **The game's yellow pointer** is put away if it stays on screen after the window closes.
- Y passes over a grayed-out green button.

## 1.0.0

- The first release: a clean mail window with Inbox, Send, Quick send and Your characters, for keyboard, controller and touch.
- **Y presses the green button** (Send, Take all of it or Take everything, Write to them) from anywhere in the window. With a controller, the button Y will press shows a Y.
- **The D-pad goes where you look:** Up and Down keep to the same column, Left and Right to the same row, back the way you came returns you, and lists scroll row by row.
