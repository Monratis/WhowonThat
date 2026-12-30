# Changelog

## 4.29.19.24

- The results window comes back with the next roll after you closed it on one still running.
- Controller: the tooltip of the picked item is smaller, and stands on the side that leaves the results window visible.
- Controller: rolls can be picked in a fight. In a group, Select stays with the roll window while you fight: Select,
  D-pad to the item, A / X / B twice to choose. Select again, one roll, a few stray presses or ten seconds without
  the D-pad (thirty in all) give the buttons back.

## 4.29.19.23

- Controller: the item picked in the roll window shows its tooltip.
- Controller: the on-screen keyboard fills the loot book search.

## 4.29.19.22

- Works with the "Gamepad support" switch of Monra Libraries: off, the game's own roll window stays on a controller.

## 4.29.19.21

- Window themes other than Canvas and Flat now look different from one another: each has its own frame, its own colours on the rows, the numbers and the status strip, and a cross in its colour.
- The close button is the addon's own cross everywhere, not the game's default one.
- Canvas, repainted: a canvas with visible brush strokes and a worn gilt rim, roll bars that reach exactly their roll, strokes torn at both ends, a painted run of the item's colour and a gilt box round the winning number. The loot summary and the loot book are painted too.
- Restart the game after this update: it adds new files.

## 4.29.19.20

- Controller: the setup guide starts on Next and the step dots are skipped.

## 4.29.19.19

- Fixed a cause of Exit Game being blocked until a reload after using "Move pop-up button" in the settings.

## 4.29.19.18

- Window theme: new "Flat" choice, a dark panel with a thin edge and a plain cross, without needing another UI addon.
- Canvas theme: the roll window is painted, with a torn canvas, rows on ink and brush strokes for the bars, the item name and the winner banner; the loot board is painted the same way and the game shows through under its title.
- Loot board: players with no loot yet show their whole name.
- Restart the game after this update: it adds new files.

## 4.29.19.17

- Loot book: every boss has a round badge with its level, coloured by how hard it is for you. Rare bosses get the game's silver dragon frame.
- Loot book: Scarlet Monastery is split into Graveyard, Library, Armory and Cathedral, and Blackrock Spire into Lower and Upper, each with its own bosses and runs.

## 4.29.19.16

- Auto Greed on Scourgestones, Dark Runes and Demonic Runes is now on by default (turn it off on the Roll buttons page).

## 4.29.19.15

- New auto roll rule: Greed or Pass on Scourgestones, Dark Runes and Demonic Runes, whatever they are worth. Off by default.
- New option to switch off the highlight and alert for a roll of 100 or of 1.

## 4.29.19.14

- Fewer blocked actions: the game's bind on pickup prompt is closed for you only when no other popup is up.

## 4.29.19.13

- Fewer blocked actions: our questions are in windows of our own (needs the newest Monra - Libraries).
- With a gamepad, the confirmation for Greed on a bind on pickup item is left for you to answer.

## 4.29.19.12

- Fixed possible Lua errors with values the game hides in combat, and with sorting the loot book.

## 4.29.19.11

- Old saved runs are packed at login, so the saved settings take less space.

## 4.29.19.10

- Fixed a Lua error at login when the settings had not been loaded yet.

## 4.29.19.9

- Works with Monra UI's bags under their new addon name.
- With GW2 UI or Tukui, "Who does what" asks who handles loot rolls.

## 4.29.19.8

- Pick the chat tab for your result lines (Chat page > Chat tab). By default it is still the tab you have open.
- The result line now works with the roll window switched off too, for a chat-only setup without the game's loot messages.
- The loot method warning's chat line now goes to the chat tab you have open, not always the first one. Its setting shows the card itself.
- Settings tidied up: "Group chat" is now "Chat" (your own line first, then the group), with a preview of the lines you and your group will read (needs Monra - Libraries 1.4.1.18). Item value, prices and the loot method warning moved to the General page.

## 4.29.19.7

- With Monra - Libraries 1.4.1.11, the loot pop-up, roll window, roll buttons and win message are moved in the Monra edit mode (also while the game's Edit Mode is open).
- New "Window theme" option: the windows can wear one of the Monra themes (Monra - Libraries 1.4.1.10). Off by default.

## 4.29.19.6

- The loot book looks like Monra Addons: the same dark panel and gold lines, a low header with its name beside the emblem, lit tabs, a bigger window, and the controller's hints inside it. Under EllesmereUI, ElvUI or TukUI it keeps their look.

## 4.29.19.5

- First published build of 4.29.19.4: a test fixed for the newer Lua on the build server.

## 4.29.19.4

- In a party, chat now gets the winner of an epic or better item, a green or blue one worth 40g or more, or anything over 50g. Raids are unchanged.
- In Monra Addons: options that need the roll window or its buttons are hidden while those are off; "Skip items worth less than" moved to the roll window.
- Corrected descriptions: two auto rolls are on by default; item value counts auction, vendor and disenchant.
- The last loot of the run shows on Who Won That's page in Monra Addons. Needs Monra - Libraries 1.4.1.5.

## 4.29.19.3

- Ctrl + mouse wheel no longer resizes the roll window: use Monra's shared window size.
- New settings on the "Roll window" page: pick the sound for winning and for not winning, or turn either off. The sound plays when you pick it, and the speaker button beside the list plays it again. Needs Monra - Libraries 1.4.1.4.

## 4.29.19.2

- The roll window, roll buttons, alerts and other windows follow the shared Monra window size (Monra - Libraries 1.4.1.3); large windows never grow past the screen.

## 4.29.19.1

- Controller, loot book: LB / RB change the filter, the tab or the boss; B goes back to the line you opened; the cursor starts on the content. Each button is drawn on what it drives.

## 4.29.19

- Controller: the roll buttons now work under the Gamepad interface style: Select picks the roll, D-pad the item, A Need, X Greed, B Pass. Each button shows what to press. D-pad or left stick up / down changes the item. No roll by accident: each choice is pressed twice, and one roll gives the buttons back.

## 4.29.18

- Loot Book: the upgrade counts come back by themselves after a level-up or a talent change when Quest Buddy does the scoring.
- Loot Book: the search of "All loot" keeps the keyboard while you type.
- Loot Book: a remembered "Upgrades" filter no longer hides all loot when nothing scores upgrades; the boss strip wraps to a second row when there are many bosses.

## 4.29.17

- Loot Book: a boss's page opens with the boss's 3D model (drag it to turn it around) and the Encounter Journal's words on the fight, with your kills and wins beside it.
- Loot Book: with Monra - Quest Buddy, a boss's page also shows a piece of the dungeon map with the boss marked (hover for the floor and the way there).
- Loot Book: filter a boss's loot by slot (Armor, Weapons, Jewelry, Other) and by what is for you (usable by your class and spec, upgrades, won by you, wishlist); every item shows its slot.
- Loot Book: a strip of boss faces on a boss's page switches bosses in one click, and "All loot" lists the whole dungeon's loot by boss under the same filters, with a search by item name; the Bosses list has a row for it too.
- Loot Book: items show their item level, and the slot and "for you" filters are remembered between sessions.
- With Monra - Quest Buddy's own weights scoring, upgrade arrows and gains come from Quest Buddy when Pawn is not answering (Quest Buddy 1.0.0.224).
- Loot Book: a new Stats tab for each dungeon: runs, items dropped, your share of them, runs since your last win, epics, your best roll, average and fastest run, who wins the most and a table of every boss.

## 4.29.16

- Fixed: a replayed /roll range and right-click on the toast preview.
- Fixed: with EllesmereUI's skin some window textures could disappear.
- Small layout fixes (loot summary button, Loot Book search box); a new player sees one setup guide at a time.

## 4.29.15

- Roll window: the legendary alert for a roll of 100 stays a little longer (5 seconds), appears where the "You won" message does, and no longer plays a sound of its own.
- Roll window: a roll of 1 now gets the opposite: a grey "Critical fail!" alert, falling tarnished coins and an ashen row (`/wwt demo fail`).
- Every further 100 (or 1) on the same item takes the alert a level up ("Double legendary!", "By the Light!", "LEEEROOOOY JENKINS!"): bigger, faster, with rays and waves of coins, and a list that unfolds to name everyone (`/wwt demo 100 100 100 100`, `/wwt demo fail fail`).
- The alerts have their own details: a spark running round the frame and winking glints for a 100; spreading cracks and dying embers for a 1.
- The roll of 100 celebration can no longer be switched off.

## 4.29.14

- The "You won" message has a new look: a bar in the item's quality colour, the item's value in the top right corner, the roll next to the title, and long item names on two lines.
- Controller: the loot book (cards, tabs, filters and rows), the loot summary and the setup guide can be used with the D-pad and A, not just scrolled and closed (needs Monra - Libraries 1.3.0).
- Controller: the roll window, loot message, Master Loot card and summary button take the pad after `/mlib pad` (put it in a macro) or the "use Monra panels and pop-ups" key binding; B gives it back.
- Alone in a dungeon or raid: loot that goes straight to your bags (uncommon and better, and wished items) is listed in the roll window's wins board and the dungeon summary, and a small message says what you got and what it is worth.
- Wins window (between rolls): a new, cleaner look. The dungeon name is centered in the header, whoever's loot is worth the most comes first and wears a crown (by number of items when there are no prices), each haul's value stands at the right, item icons are bigger with readable roll numbers, the newest win is framed in gold, and players with nothing yet take one thin line.
- Loot summary window: a new look matching the roll window (compact header with the dungeon name, class colored bars, a crown on the top looter).
- Settings (Monra Addons hub): the roll buttons layout, quality colour, roll result and loot summary window are picked from pictures.
- Setup guide: a new step for the look of the roll buttons (layout and quality colour), picked from pictures.
- Roll window: the numbers turn like slot machine reels and snap into place the moment the result is known.
- Roll window: anybody's roll of 100 is celebrated with the game's legendary loot alert above the window, a fountain of gold coins and the legendary sound, and the row of whoever rolled it turns to gold (`/wwt demo 100`).
- Roll window: rows changing places no longer show through each other, and the class effects stay off the names.
- Sparks and drifting particles are gone from the roll window, the roll buttons and the win toast; the winner's row gets an outline in the item's quality colour instead.
- `/wwt demo` and `/wwt test` play every kind of roll one after another, from a grey item to a tie and a Master Loot /roll.
- The reels and the roll of 100 can be switched off in the settings, picked from pictures.
- The winner is shown as soon as the game decides a roll, without waiting for the numbers to spin in.

## 4.29.13

- Controller support (new): scroll and close the loot summary and loot book with a gamepad; the roll buttons yield to the game's own in the Gamepad interface style.
- Settings: the quality checkboxes are now two "from this quality" lists.

## 4.29.12

- Monra - Libraries is now a required dependency (install it from CurseForge); the addon's own copy of the "who does what" conflict handling is gone, the shared one is used.

## 4.29.11

- The shared "Who does what" window names the /eb command of Monra - EasyBags.

## 4.29.10

- New name and logo: **Monra - Who Won That**. Settings, commands and saved data stay as they were.
- Item values can come from Monra - Quest Buddy's auction scan.
- With Monra - Libraries installed, its auction prices fill in when no price addon knows the item.

## 4.29.9

- **Every loot change by the group leader is announced**: a card at the top of the screen, a sound and a chat line when the leader changes the loot method, the master looter or the loot threshold. Before, only Master Loot turning on or off raised the alert. The setting is now called "Warn about loot method changes".
- Fixed: the "Master Loot is OFF" card repeated the word "Loot" in front of the loot method's name.

## 4.29.8

- **Auctioneer prices**: Who Won That now reads Auctioneer too, next to Auctionator and TradeSkillMaster; items with a random suffix ("of the Bear") are priced only by their own suffix.
- **"Who does what"**: with Auctioneer installed you choose who shows the item value in tooltips, the same as with Auctionator and TradeSkillMaster.
- Internal cleanup: the loot book is split into smaller files.

## 4.29.7

- **"Who does what" window: one section per addon**: Monra Bag System, Quest Tracker Pro, Who Won That and EllesmereUI each get their own section with their questions and answers, open questions first. A section with several rows has a "<addon> for all" button that gives that addon every one of its jobs. The old "All: ours" / "All: theirs" buttons are gone.
- **The window opens by itself at login for every new conflict**: also for one that went away and came back (for example a module turned off and on again). Before, a question shown once never opened the window again. The first login with this version opens it once if any question is still unanswered.
- **Conflicts are found during play too**: the window looks again when an addon loads, after combat and every 10 seconds out of combat, so a conflict that starts mid-session (a setting turned on in another addon's options) opens it right away.
- **Fixed: picked addons and EllesmereUI modules were not really turned off**: the game's AddOns list names a character by its GUID, and the old call with the character's name did nothing. Picks saved that way are applied once at the next login, and the window offers the UI reload. The window's texts no longer talk about "our addons": the subtitle says "When two addons do the same job, pick which one does it." and the automatic section is "Settled automatically".

## 4.29.6

- **"Who does what" window reworked** (shared by Monra Bag System, Quest Tracker Pro and Who Won That): each feature is one line, even when two of the addons report the same hand-over, so nothing is listed twice. Every question has a two-sided switch naming both addons; with several questions open, "All: ours" and "All: theirs" answer them at once. An answer stays where you clicked it instead of jumping to another section. Automatic hand-overs are short lines: who does it, and instead of whom. The window fits its content and the screen, and longer lists get a scroll bar.
- **Whole addons and EllesmereUI modules are turned off properly**: when an EllesmereUI module and an addon made for the same job are both on (EllesmereUI Nameplates and Plater, Damage Meters and Details!, Unit or Raid Frames and Cell / Grid2 / VuhDo, Action Bars and Bartender4 / Dominos, Chat, Minimap, Quest Tracker and Kaliel's Tracker, Bags and Bagnon / Baganator, Group Finder), the window asks which one you want. The one you do not pick is turned off for this character, the way EllesmereUI's own module switch does it, and the window offers the UI reload. "Ask again" before the reload turns it back on.

## 4.29.5

- Raid fix: when more rolls are open at once than the roll buttons have rows (8), the extra rolls now wait and take the next free row, with a "+N" count at the top. Before, those rolls got no buttons at all and could not be rolled on.
- A long raid no longer stops recording loot in the summary once its list is full: the oldest low-quality item (such as a trash green) makes room, so the last bosses' loot still shows.
- Master Loot in a raid: when the item is put up without a roll range, the range most players roll in counts. Before, the first /roll set it, so one joke "/roll 1000" made everyone's normal /roll not count.
- Master Loot in a raid: a raid assistant can now put an item up for /roll too, with a raid warning or a message that asks for a roll. An assistant who just links an item in chat does not start a roll.

## 4.29.4

- Raid ready: in a 40-player raid an older copy of the addon now hears about a newer version from one member instead of from everyone at once, so the hidden addon channel stays quiet.
- Less work in big groups: the bursts of roster changes a raid sends are read once instead of dozens of times, and the chat filter no longer checks other addons' settings on every loot line of other players.

## 4.29.3

- Roll window polish: roll rows are a little taller, item names are outlined and the small texts are 12 px instead of 11, so they read better on busy backgrounds. The queue panel icons are bigger.
- A long details line (for example on legendary items) is no longer cut off.
- Hover the red or yellow warning icon next to a player's name to see what it means (Need on gear the class cannot use, or for a spec the player is not in).
- Rows of players who passed are less faded, so their text stays readable.

## 4.29.2

- Master Loot items on the queue panel: the dice shows how many players have rolled, your own roll is on the icon, and the tooltip lists who rolled. The Need / Greed counts are hidden there because they do not apply.
- Future-proofing for WoW Forever: the addon now uses the game's current functions instead of old ones that Blizzard keeps only for compatibility. The wishlist alert, the summary waiting for the end of a boss fight, group announcements, whispers and chat links keep working when those old functions are gone.

## 4.29.1

- The Master Loot explanation (click the card or the [Master Loot] word) now also covers fair play: Master Loot is a normal, allowed way to share loot and most groups use it fairly, but it lets one player keep items - so agree on the rules in chat before the boss. Game support usually does not step in on loot disputes; real scams or harassment can be reported with the game's Report option.

## 4.29.0

- Master Loot warning: a card at the top of the screen, a sound and a chat line when the group turns Master Loot on or off, and as soon as you join a group that already uses it (also at login). It sits under Quest Tracker Pro's alert when one is on screen.
- Click the card, or the [Master Loot] word in the chat line, to see what Master Loot means for you.
- Master Loot rolls in the roll window: when the master looter (or the leader) puts an item up in raid, party, instance, raid warning or say chat, the window shows it at once. Every /roll from the group spins in like a normal roll, and once the item is handed out the window shows who got it and moves on. Several items in one message go to the queue panel.
- A dice button in the window rolls for you in the range the group uses: /roll 1-100, or e.g. "/roll 10" when the message asks for it.
- Items handed out without a roll are shown too, and Master Loot items appear on the board, in the chat result line and in the dungeon summary.
- New setting "Warn about Master Loot" on the roll window page (on by default).

## 4.28.1

- The panel beside the roll window shows your own roll on items that are not on screen: your pick (Need, Greed or Pass) on the icon's corner and your number on the icon, like a stack count.

## 4.28.0

- Several items rolled at once: a slim panel sticks to the side of the roll window (the side with more room on screen) with one line per item - its icon and how many players chose Need and Greed. The item on screen is highlighted; decided ones are faded.
- Hover a line to see who chose Need, Greed or Pass and their numbers. Click it to show that roll in the window right away; it stays there until it is over, and the item you left comes back afterwards with its full result. Shift-click still links the item.
- /wwt test now rolls three items at once, so you can see the panel.

## 4.27.8

- One "Who does what" window for Who Won That, Monra Bag System and Quest Tracker Pro: every feature another addon does too, from all three addons, in one place and one look. Questions waiting for your answer come first, then your choices, then what the three addons settle among themselves.
- /wwt conflicts (and /wwt conflicts choose) opens that window; /wwt conflicts list still prints the list in chat. A choice takes effect as soon as you click it, and "Ask again" brings back the default.
- At login there is one chat line and at most one question for all three addons, not one per addon. It waits while the first-use setup guide is open. Your earlier choices are kept.
- The Integrations page is shorter: "Handled conflicts" shows the counts and a "Who does what..." button instead of the whole list.

## 4.27.7

- Handled conflicts: no feature runs twice. With Monra Bag System or Quest Tracker Pro, the addon that owns a shared feature does it and Who Won That leaves its own copy out by itself (the Loot Book's bank count, party quest progress), and takes it back when that addon is gone. You get one chat line about it per character.
- With other addons that do some of the same (EllesmereUI's or ElvUI's roll buttons and roll results, Auctionator's or TradeSkillMaster's item values in tooltips), Who Won That asks you once who should do it and changes nothing until you answer. Change your answer later with /wwt conflicts choose or on the Integrations page.
- New /wwt conflicts lists what is handled and who does it; the Integrations page has the same list under "Handled conflicts".
- For other addons and conflict checkers: WhoWonThatAPI.GetHandledConflicts() and conflictProtocol = 1, and the .toc says which addons Who Won That steps aside for.
- The Integrations page links to Quest Tracker Pro's real CurseForge page (the old link was broken). On CurseForge, Monra Bag System, Quest Tracker Pro, Pawn and Auctionator are listed as optional companions.

## 4.27.6

- No doubled tooltip lines with the companion addons: the Loot Book leaves out its own bank count while Monra Bag System already shows "In Bank" in the tooltip, and a party member's quest progress that Quest Tracker Pro already lists is not repeated.
- With Monra Bag System: items you marked as junk there get an auto Greed (or Pass, your choice) after the usual countdown. Never Need; wishlist items, quest items and Pawn upgrades are still left to you. The option is on the Roll buttons page and shows only with Monra Bag System.
- With Monra Bag System: the Loot Book's item tooltips show how many you have in your bags and in your bank (the bank from Monra Bag System's last bank visit).
- New accent color "Monra Bag System": the windows follow Monra Bag System's accent, also when you change it there. Listed only with Monra Bag System.
- The Integrations page lists Monra Bag System next to Quest Tracker Pro.
- Less work with the companion addons: the "Monra Bag System" and "Quest Tracker Pro" accents are no longer read from that addon every frame while roll buttons are shown; a change there still shows at once.
- Item values: a bag addon pricing every slot no longer makes the price addon look up the same disenchant materials again for every piece of gear, and values refresh right after an Auctionator scan.
- The open Loot Book redraws once for a burst of Quest Tracker Pro quest log updates instead of once per update.

## 4.27.5

- Shared prices: everyone in the group now ends up with the same price. A roll window that was already open kept the price it was opened with and never showed the group's newer scan; it now updates when the scan arrives.
- Shared prices: two scans from the same day no longer leave each member with their own number; the lower price wins for everybody.

## 4.27.4

- Roll window: "Rolling..." and the winner line ("X wins!") are centered on the caption strip under the item.

## 4.27.3

- Auto Greed on items your class cannot use and on junk (materials, gems, consumables, gear below your item level) is now on by default, also switched on once for existing players. Turn either off in the settings and it stays off.

## 4.27.2

- Auto Greed on items worth under 1 gold is switched on once more for everyone who still had it off (including players who updated earlier); turning it off again afterwards sticks.

## 4.27.1

- The end-of-dungeon pop-up is redesigned: the dungeon's picture in a framed tile (left out when a dungeon has none), the name centered above a thin accent rule, a small label above the name, the most valuable drop of the run (highest price, else highest quality) with its icon and winner, a stats line (value, items, players, run time) and a fade-in.
- Rolls that finish shortly after you leave the party now still count in that dungeon's summary; the pop-up waits a few seconds for them.

## 4.27.0

- Group members share their newest Auctionator scan: when an item drops, whoever scanned it most recently tells the group (only that item, over the hidden WWT channel), and everyone shows the value from the newest scan. Your own Auctionator data is never changed.
- A scan is only replaced by a scan from a later day and a price far from your own is ignored. The new "Share auction prices with the group" option (Dungeon summary page) turns it off.

## 4.26.1

- The loot board between rolls matches the new roll window: a faint top edge on each row and a dark plate under the sum of a player's loot.
- Players who have won nothing yet step back on the board (your own row stays bright), so the winners stand out.

## 4.26.0

- Roll window redesign: each roll is now a slim meter along the bottom of its row (a 0 to 100 track with quarter marks and a class colored bar), so names and numbers stay readable on a plain dark row instead of sitting on a bar of their own color.
- Player names fit on one line (name, then the surname smaller and fainter); the minor part of the name is easier to read.
- The state of the roll ("Choosing...", "Rolling...", your place) sits on its own caption strip under the item, and the winner is announced larger with the name in their class color.
- Calmer motion: the item name no longer blinks (the legendary name fades in once), spinning numbers keep a steady color and no longer show a moving bar that could be mistaken for a result, and the looping light that swept over the header is gone. Flat colors replace most gradients in the header and on the bars.
- Rolls land in an unpredictable order with a short suspense for the deciding number; class effects play on the bar, not over the player's name.
- Rows of players who passed are easier to read.

## 4.25.0

- Group announcements can be limited to item qualities: tick which ones are posted (grey/white, green, blue, purple, orange). The roll window still shows every item.
- Raids can have their own announcement settings: the same as the party (default), off, or their own detail level and qualities - for example only epics in a raid while the party gets everything.

## 4.24.4

- Auto Greed on items worth less than 1 gold is now on by default (also for players who had it off at the old default; set it to 0 to turn it off).
- Right-click a roll button with an auto roll countdown to cancel the countdown and pick yourself. The button's tooltip and the setup guide say so too.
- In large raids, the roll window now caps at 12 rows, showing the top rolls and pinning your own row below them when it falls outside.
- Player names in Cyrillic and CJK scripts now render properly using font families instead of boxes.

## 4.24.3

- "Auto Greed on items worth less than" now limits every auto Greed rule: an item worth that much or more never gets an auto Greed, not even a material, a gem, much lower gear or gear your class cannot use. Items with no known value are not affected.

## 4.24.2

- New option "Auto roll delay" (Roll buttons settings and the setup guide): how long the countdown on a button runs before an auto roll is made. The default is now 20 seconds instead of 10.
- When you win a roll, the game's "You receive loot" line for that item is hidden: the addon's own result line already says it. Other loot keeps its line.
- The result line now goes to the chat tab you have open instead of always the first one.

## 4.24.1

- The star and skull "Lucky" / "Unlucky" badges next to names on the loot board are gone: they only added clutter.

## 4.24.0

- **Full names**: the roll window, the loot board and the dungeon summary show a character's first name and surname. In the roll window and on the board the surname sits under the first name, a little fainter.
- **Players who are not there are greyed out**: a group member outside the dungeon (or offline) cannot roll, so the roll window greys them out with "Not here", leaves them out of the "Choosing..." count and does not wait for them.

## 4.23.1

- **Smooth first open of the loot book**: the dungeon pictures load only for the cards you can see (the rest as you scroll), and the upgrade counts of dungeons outside your level range are made in the background after the book opens, instead of all in one go. The first click on the book no longer makes the game stutter.

## 4.23.0

- **A livelier roll window**: every roll bar has a soft sheen and a bright edge where it ends, each number sits on a dark plate so it stays readable on any class color, a thin line in the item's quality color runs along the top, and the roll timer carries a spark and warms from your accent color to orange before it turns red in the last seconds.
- **Faster loot book**: with Pawn, the dungeons in your level range are checked first, so their cards show your upgrades almost at once; their loot is checked in the background a little after login, before you ever open the book. The upgrade counts fill in while you watch instead of all at the very end, and the checking pauses during fights.

## 4.22.6

- Updated the release build pipeline to current GitHub Actions versions; no changes to the addon itself.

## 4.22.5

- Live accent and font updates now apply immediately to the end-of-dungeon pop-up button, roll buttons, loot toast, and flat summary frame borders.
- The end-of-dungeon pop-up placement preview returns to its normal width after a long item name, and the setup guide keeps its window position when switching languages and hides the auto-roll countdown when roll buttons are off.
- Dungeon end detection now resolves localized boss names from loot history against the Encounter Journal ID when encounter-end events do not fire.
- Improved WoW Forever character name matching when both names include surnames, roll-line number parsing, item preloading for boss wishlist lookups, and Encounter Journal state restoration.

## 4.22.4

- The end-of-dungeon pop-up is text only: the dungeon's name and what you won, without the icon tile.

## 4.22.3

- **Quests tab you can read at a glance**: a dungeon's quests are grouped under headings: ready to turn in, in your log, you can take, needs an earlier quest, level too low, done. Each one has the game's quest mark, and quests in your log show the items still to get and who drops them.
- **Dungeon cards** say how many quests you can still take there and how many are in your log.
- **Quest items from bosses** (with Quest Tracker Pro): a boss that drops an item one of your quests needs is marked in the boss list, and its page lists those items first (click: the quest in Quest Tracker Pro, where and from what; Alt-click: waypoint).
- Quest Tracker Pro can open the Loot Book right on a boss's page.
- Without Quest Tracker Pro the Quests tab is still there and says what that addon adds.
- The Loot Book opens beside Quest Tracker Pro's tracker or quest details instead of covering them.

## 4.22.2

- "Would not use" is smarter: an item is only yours when it has a stat your spec picks it for. A caster orb or staff with intellect and spell power is no longer a hunter's item just because hunters can use intellect; the stat lists follow the WoW Forever stat priorities (hunters, enhancement shamans, protection and retribution paladins, feral druids and others).
- Held in off-hand items (orbs, tomes) are never wanted by warriors, rogues and hunters.
- Auto Greed on items below your value now also takes gear you would never wear (wrong class, or stats for another spec than yours), even when Pawn calls it an upgrade or it binds on pickup.
- The "would not use" rule now runs before Pawn's upgrade check, so a caster orb in a hunter's empty off hand is no longer held back by Pawn's arrow.
- Recipes for a profession you have and do not know yet are never auto rolled, however cheap. Known recipes and recipes for professions you do not have are only worth their price.
- `/wwt test` now lists your professions, checks that the "Already known" tooltip works and says what would happen to each recipe in your bags.

## 4.22.1

- Auto Greed on items your class would not use now also covers bind on pickup gear (the bind prompt is confirmed for you); before, such items were left to you.

## 4.22.0

- The Loot Book now lists all nine WoW Forever dungeons (Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, Shaper's Terrace) with every boss and its loot, also before you have run them.
- The new dungeons sit in level order among the classic ones and have their own pictures on the cards and dungeon pages.

## 4.21.0

- Added optional two-way integration with **Quest Tracker Pro** (both addons keep working completely independently when the other is not installed):
  - **Auto-Roll protection**: Auto-Greed and Auto-Pass leave items alone when they start an unfinished quest for your character or are needed for an active quest, while already-completed quest starters can still roll normally.
  - **Quest markers & tooltips**: roll buttons, the roll window header, and item tooltips mark quest starters (`!`) and needed quest items (`?`), show quests you already finished as `Quest done`, and display party members' quest progress.
  - **Loot Book Quests tab & filter**: added a **Quests** filter chip and open-quest / upgrade counts on dungeon cards, a **Quests** tab on each dungeon page showing quest givers, turn-in locations, and rewards with upgrade tags (click to open QTP quest details, Alt-click to set a waypoint), and quest starter badges on boss drops.
  - **Cross-addon bridges & polish**: exposed `WhoWonThatAPI` (wishlist items, boss drops, item values, end-of-run callbacks, theme info), added Quest Tracker Pro's accent color (`QTP`) and **Integrations** entry, and keeps top-of-screen QTP notifications below the end-of-run summary button.

## 4.20.0

- Settings are now saved per character. Your current settings carry over to every character; a new character starts from the settings you used last.
- Auto Greed on junk now takes every gem (Malachite, Tiger's Eye...) and material even with Pawn installed (Pawn's missing answer for them held the roll back).
- Auto Greed on junk also covers grey items and miscellaneous odds and ends (not mounts or pets), and gems and materials that bind on pickup: the bind prompt is confirmed for you. Bind on pickup gear is still left to you.
- The end-of-run button shows the icon of the item you won (the dungeon picture used to cover it, which could leave an empty-looking tile), and it widens for a long item name instead of cutting it.

## 4.19.5

- Fixed the real cause of false ties and huge numbers (e.g. 30329345) in the roll window and on the board: the game's roll lines in chat carry a loot history number, which was read as the roll. Old runs no longer show these numbers either.

## 4.19.4

- Fixed every player showing as tied with a huge number (e.g. 29345282) when the game reported a junk roll before the real one; the real rolls then looked like tie-breaks.
- Fixed item values counting the disenchant value for characters without Enchanting when the game or another addon gave an unclear answer, which could show a green worth 70 silver as 2 gold.

## 4.19.3

- Fixed boss names on Russian, Korean and Chinese clients: all bosses of a dungeon were treated as one, mixing their loot book stats and portraits.
- Fixed a roll staying stuck in the roll window for minutes when its item turned out to be below the minimum value only while it was being rolled on.
- Fixed tie-breaks showing the same number twice ("87 » 87") and a second copy of an item being taken for the first copy's tie-break.
- The roll window's board starts fresh after leaving the group instead of adding open-world wins to the finished dungeon.
- Entering another wing of Dire Maul or Stratholme now starts a new run.
- Auto-Greed on junk now compares a one-handed weapon with a worn two-hander, and tries again when the item data arrives late.
- Group announcements: no double sending after leaving and rejoining a group quickly, and the right channel after a party becomes a raid; Dungeon Finder groups are tracked like home groups.
- Smaller fixes: your own wins are recognized from the loot history flag too, Scarlet Leggings no longer count for both Herod and Mograine, the loot book search updates when item names load, the custom accent color shows in the options dropdown, Edit Mode leaves frames owned by ElvUI/TukUI/SpartanUI alone, and the auto-Greed tip no longer says item values must be shown.

## 4.19.2

- Updated `/wwt test` to play a staged live showcase of the roll buttons, roll window and loot toast, end-of-dungeon pop-up, and summary window; the end-of-dungeon pop-up now displays each dungeon's group finder icon.
- Fixed dragging the roll window and end-of-dungeon pop-up button after using Edit Mode, and fixed the roll window reopening during its close fade-out when "Fade after" is off.
- Fixed false tie-breaks when two simultaneous drops share an item ID, and cleared pooled row animations before reuse.
- Fixed WoW Forever character surnames in group roster merging, self-highlighting, and spec lookups, plus missing classic gem IDs in the ignored-items filter.
- Fixed open roll buttons not refreshing their item price/Pawn upgrade when late item data or equipment changes arrive.
- Fixed "Minimum value" and auto-Greed thresholds stopping when "Show item values" is turned off, cancelled queued group announcements cleanly when leaving a group, and checked addon-message send failures for guild version retries.
- Fixed archived run durations across logouts/reloads, multiple boss death chat messages within 10 seconds when fight events are absent, Read-only Run rows in the loot book inheriting wishlist Alt-click, Setup restyle/accent updates without leaking hooks, and Setup's sample summary drag overwriting the real window position.

## 4.19.1

- Smoother during loot rolls: the roll window no longer rebuilds the item header and re-reads item stats on every roll, each loot line in chat is read once instead of twice, and other addons' messages (boss mods in raids) are skipped at once.
- The loot summary window keeps its scroll position when someone wins an item while it is open.
- Turning "Show item values" off now takes the value out of the roll window at once.
- The loot book redraws faster (boss lists and dungeon names are worked out once).
- The auto roll countdown and the roll buttons' timer bars do less work every frame.

## 4.19.0

- Ties are shown in the roll window: when the best numbers are the same, the tied players get a TIE badge, the game's extra roll spins and lands next to the first number (e.g. 55 » 87), and the winner is decided by it. The chat result line shows both numbers too.
- The roll window reacts to the game's rolls at once (it used to wait a quarter of a second before looking at each update).
- A new sound when you roll and lose.
- The loot summary: the gold total and the item count never run under the Details and Close buttons any more; a long total leaves out the copper, then the silver.

## 4.18.1

- The own loot toast is no longer an option: it is always on while the roll window is.
- The Pawn upgrade arrow is no longer an option: it always shows when Pawn is installed.

## 4.18.0

- Choose the accent color of the addon's windows: gold, blue, green, purple, red, silver, your own color from the color picker, or "Match my UI" to take EllesmereUI's / ElvUI's accent (Settings > Who Won That, under Look; also in the setup guide). The default is now a clean gold, no longer the UI's accent.
- The loot summary window now has the same header as the loot book: the emblem, the title in the journal font and the addon's name under it.
- Easier to read: small text in every window is a little bigger, grey secondary text is brighter, and the text on the loot book's dungeon pictures has a shadow and a darker band behind it.
- One shared set of colors across all windows, so the same thing (a win, ninja loot, an upgrade, Need / Greed) always has the same color.

## 4.17.0

- New setup guide: the first time you use Who Won That, a small window walks you through the main choices one step at a time - language, the roll window, the roll buttons and auto rolls, group chat, the dungeon summary and other addons. Every step shows what you are setting: a sample roll plays in the roll window (with the chat line and the toast), the roll buttons appear as they will look (N / G letters, Pawn's arrow, the auto Greed countdown), you see the exact line your group would read, and a sample loot summary opens next to the guide. The Addons step lists what Who Won That found and recommends Pawn and GearQuest Forever when they are missing. It shows once (players updating from an older version are not interrupted); open it again any time with /wwt setup or the Setup guide button in the settings.
- The auto roll option for gear your class would not use is now easier to find: it is called "Auto roll on gear not for my class (e.g. mail for a mage)" (Settings > Who Won That > Roll buttons, under Auto rolls).
- Auto Greed on junk now also takes Waylaid Supplies crates (recognized by their English names).
- The auto roll countdown now sits in the middle of the coin (and the dice) on the roll buttons, instead of under it.

## 4.16.6

- Fixed a Lua error (BookArt.lua:68) shortly after login, while the loot book's dungeon pictures were read in the background.

## 4.16.5

- New auto roll option: Greed on junk - materials, gems, reagents and consumables (also the ones with no known value), and gear at least 15 item levels below what you wear in every slot it fits (Settings > Who Won That > Roll buttons). Off by default, never Need; wishlist items, Pawn upgrades, bind on pickup items, recipes, mounts and pets are always left to you.
- The end of a dungeon is now also found in game languages whose death messages use numbered fields.
- Slightly less work per chat line and per frame while a roll is running.

## 4.16.4

- New option: show Need and Greed as a colored N and G instead of the dice and the coin - on the roll buttons, in the roll window and in the loot summary (Settings > Who Won That > Roll buttons).
- The settings are split into pages: General, Roll window, Roll buttons (with the auto rolls), Group chat, Dungeon summary and Integrations, so each page stays short.
- A setting saved with a broken value now falls back to its default instead of breaking its control in the panel; everything else you chose is kept.
- The moved roll buttons keep their place on screen after a change of resolution or UI scale.

## 4.16.3

- The roll buttons (Need / Greed) can be moved: in Blizzard's Edit Mode, ElvUI or TukUI (/moveui), SpartanUI and EllesmereUI's Unlock Mode. While the editor is open a stand-in shows where they go; with more rolls at once the rows still grow up from the spot you chose. Until you move them they stay where the game's own roll popups would be.

## 4.16.2

- The loot book shows each dungeon's level range on its card and on its page.
- Dungeons with nothing for you are greyed out in the loot book: the ones outside your level range, and (with Pawn) the ones where Pawn found no upgrade among all their items.
- Dungeons you have not played yet keep their picture in color, only slightly dimmed, so they no longer look like the greyed-out ones.

## 4.16.1

- Fixed: the end-of-dungeon pop-up button could show an empty square instead of the dungeon's picture. It now uses the loot book's dungeon picture, and the item you won (or the loot bag) always shows underneath when the game has no picture.
- Fixed: auto rolls now always leave Pawn upgrades to you, even with Pawn's upgrade arrows hidden in the settings, and while Pawn has not finished checking an item.

## 4.16.0

- New: a wishlist. Alt-click an item in the loot book to put it on your wishlist (a gold star marks it). When a wished item drops or its roll starts, you get a message in the middle of the screen, a line in chat and a sound, and the roll buttons and the roll window show the star.
- New: optional auto rolls, all off until you turn them on in the settings: Greed on items worth less than a value you choose, and Greed or Pass on items your class would not use (the ones a Need would flag as ninja loot). The addon never rolls Need for you. An auto roll waits 10 seconds with a countdown on its button, so you can still pick yourself. Items on your wishlist, Pawn upgrades and Greed on bind on pickup items are always left to you.
- New: a gear button in the loot book's bottom right corner opens the settings on top of the book.
- The loot book's header has its name centered and a bigger logo without the dark square behind it.

## 4.15.2

- Fixed: Stratholme still had no picture in the loot book on WoW Forever; it now uses the game's own Stratholme art.

## 4.15.1

- Fixed: the Dire Maul and Stratholme wings had no picture in the loot book.

## 4.15.0

- The loot book has a new look: a proper header with its name in the game's journal font, a flat search box and one joined group of filter buttons that match your UI addon, framed dungeon cards that light up in your accent color under the mouse, and gold names for the dungeons you have played. The extra Close button at the bottom is gone (use the X or Esc).
- Dire Maul (East, West, North) and Stratholme (Main Gate, Service Entrance) wings are dungeons of their own in the loot book: each wing gets its own card, its own loot and its own five saved runs. The map you stand on tells the wing, even before a boss dies.
- The loot book no longer freezes the game when opened for the first time: the dungeon pictures are read in the background a while after login.
- More dungeons get a picture in the loot book (also the dungeon journal's lore art).
- Item values are remembered for a minute, so the windows redraw faster during busy loot.
- Fixed: a text with a fraction in a number could raise an error on WoW Forever (Lua 5.4).
- Fixed: one failed group announcement could stop all later announcements until a reload.

## 4.14.0

- Off-spec Need: the addon now knows what each spec wears. A Need on an item the class can use but the player's current spec would not (strength gloves for a restoration shaman) gets a yellow icon in the roll window and "off-spec" in the loot summary. Ninja loot stays red.
- Specs are shared between copies of Who Won That in the group, and heard from addons that announce them (EllesmereUI, MaxDps). No other addon is needed.
- Ninja loot check fits Forever: shamans, druids and paladins may Need strength, agility and intellect gear, hunters intellect too; attack power, spell damage and healing count as well (healing gear is no warrior's).
- Ninja loot also covers weapon types a class never uses (a sword for a shaman, an axe for a druid), off-hand weapons for classes without dual wield, and another class's relic (totem, idol, libram).

## 4.13.1

- The "newer version available" notice is remembered: once the addon hears of a newer version from your group or guild, it reminds you in chat at every login until you update.

## 4.13.0

- New: the loot book (`/wwt book`), a dungeon journal for your own runs. The front page shows every dungeon as a picture card in level order, also the ones you have not played yet.
- Search the loot book by dungeon, boss or item name, and filter the cards: played, not played, favorites, upgrades.
- A dungeon has two tabs. Bosses: each boss with its portrait and everything it can drop - hover an item for its tooltip - plus who won it and in how many kills it dropped. My runs: your runs (when, how long, with whom) and inside a run who won what, boss by boss, with trash loot under "Other loot".
- The loot book knows what every boss of the classic dungeons can drop (about 700 items from 150 bosses); for other dungeons it lists what you saw drop.
- With Pawn installed, the loot book marks the items that would be a real upgrade for you (+20% or more) and counts them per boss and per dungeon.
- New: runs are saved. A `/reload` (or a quick relog) inside a dungeon carries on with the same run: the loot summary and the roll window's board keep what was already won.
- The book keeps the last 5 runs of each dungeon. A run where you won an epic (or better) is starred as a favorite and kept for good; click the star to add or remove any run yourself.
- The summary's "Details" view lists the items under the boss they dropped from.
- New: a minimap button. Left-click opens the loot book, right-click the settings; drag it around the minimap, or turn it off in the settings. The entry in the minimap's addon menu opens the loot book too.
- Fixed: the end of a dungeon is recognized much more reliably. Loot from the last boss now counts as its kill (some fights never report their end), and a dungeon the addon does not know ends once every boss the dungeon journal lists is down - no more waiting until you leave the group.
- The end-of-dungeon pop-up shows the dungeon's own icon, and clicking it opens that run's page in the loot book (loot boss by boss).
- The run history is stored compactly and read only when the loot book opens, so it stays small and fast even after years of runs; a damaged entry is skipped instead of causing an error.

## 4.12.2

- Changed: the board no longer shows each player's average and best roll under the name; the rows are cleaner (the Lucky / Unlucky badges stay).
- Changed: the small "vendor" / "DE" tag next to a value is gone; the value alone is shown.
- Changed: where space is short (a narrow roll window, a long item name on the roll buttons) a value leaves out the copper, and then the silver.

## 4.12.1

- New: an item's value is now the most it can bring: its auction house price, its vendor price, or - if you have Enchanting - what its disenchant materials sell for at the auction house. A small "vendor" or "DE" tag next to the value says when it is not the auction price.
- Bind on pickup items (no auction house price) are valued by vendor or disenchant and are never hidden by the "skip items below" limit, since someone may still need them.

## 4.12.0

- New: with Pawn installed, an item that is an upgrade for you shows Pawn's green arrow and the gain (e.g. +12%) on the roll buttons and in the roll window. Can be turned off in the settings.
- New: an "Integrations" page in the settings lists every optional addon Who Won That works with, what it adds, whether it is active, and a link to its download page.
- Improved: under EllesmereUI, ElvUI or TukUI the windows take the UI's own panels, fonts and outlines, and their thin edges stay one pixel sharp at any UI scale.
- Improved: in a big raid on a small screen the roll window shows the players that fit and counts the rest.

## 4.11.10

- Fixed: with several items rolled at once, the roll window no longer waits on one item someone is still choosing on. Items come in the order the game asked for them, but those the group has already decided are shown right away, and the window comes back to the undecided one afterwards.

## 4.11.9

- Fixed: a win played two sounds (the game's toast and the addon's). While the addon's loot toast is on, the game's "you won" toast stays away entirely; items the roll window does not show get the addon's toast and the win sound right away.

## 4.11.8

- In a dungeon or raid, `/wwt` and the minimap button open the roll window (the board between rolls); elsewhere they open the settings as before. New `/wwt options` opens the settings anywhere.

## 4.11.7

- Fixed: players were listed twice on the roll window's board (once from the group, once with their surname from the loot history, e.g. "Monra" and "Monra Greytusk"). Each player now has one row with their wins and luck; the loot summary joins the two names in either order too.

## 4.11.6

- On the Need / Greed / Pass rows the item's value now sits on the name's line at the right, clear of the countdown bar.

## 4.11.5

- Every win effect now stays inside its window: no more darkening of the whole screen for a legendary, no more rings growing out of the icon, and a smaller light and rays behind the icon (in the roll window and the loot toast).

## 4.11.4

- The Need / Greed / Pass rows show the item's auction house value under its name (with a price addon that knows the item); 20 gold and more in gold.

## 4.11.3

- The Need / Greed / Pass rows are a size smaller again: still easy to see and to click, without taking over the screen.

## 4.11.2

- Bigger Need / Greed / Pass rows (taller, wider, larger buttons, icon and countdown), a little higher above the game's roll popup spot.

## 4.11.1

- The Need / Greed / Pass buttons sit where the game's own roll popups would be: wherever your UI (ElvUI movers, EllesmereUI Unlock Mode and the like) has placed them, otherwise in the game's spot in the middle above the action bars - instead of on top of the roll window.

## 4.11.0

- Rarer items get a bigger finale, always in the item's own quality color and without flashing: grey and white stay quiet, green sends a light over the winner and a few motes, blue a thin ring from the icon, purple dims the rest of the window while the last number spins and blooms behind the icon, and a legendary fades its name in, lets embers drift up and leaves slow rays behind the icon.
- With a price addon the auction house value shows in the roll window and counts up after the win; an item worth 100 gold or more gets the finale of the next rarity, 500 gold or more at least the epic one.
- The roll window opens the moment a roll starts, with your group waiting, and the numbers start spinning as soon as a player chooses.
- Need, Greed, Disenchant and Pass right at the roll window, in place of the game's roll popups (can be turned off; that takes a /reload). The addon stays out of the way when EllesmereUI's or ElvUI's own roll list is on, and under the Gamepad interface style.
- When you win, the addon shows its own loot toast in the item's rarity look once the numbers have landed, in place of the game's toast for that item (can be turned off).
- You hear the win sound when you win, a different one when you rolled and lost, and the coin when you were not in the roll.
- `/wwt demo` takes a quality and `win`, e.g. `/wwt demo legendary win`.

## 4.10.3

- Roll bars are in each player's class color, in a deep shade so the class-colored name on top stays easy to read.
- Every class lands its number in its own way: the warrior slams the bar, the rogue dashes, the hunter fires an arrow, the mage leaves frost, the priest glows, the paladin radiates, the druid grows, the shaman strikes lightning, the warlock burns fel fire.
- New option: how long a result stays before the roll window fades away, or never. The default is now 10 seconds (was 5).
- Back in chat, but short and only for you: one line per result with the item, the winner and the roll. Click the item to see its tooltip and replay the roll in the window. Can be turned off.

## 4.10.2

- Epic items no longer flash a white box behind the item while the group is choosing; the purple glow breathes from the start.
- Items show their quality color right away, even before the game has loaded them (the first roll or `/wwt test` after login was white for a moment). The item type, slot and level appear as soon as the game has them.
- `/wwt test` and `/wwt demo` play a fuller sample: three Need, two Greed that drop out, and a ninja winner.

## 4.10.1

- New roll window: every loot roll plays live in a small window - who chose Need, Greed or Pass, the numbers spinning in like a slot machine (the best one lands last), and the winner with a crown, a flash and sparks. Close finishes are called out.
- Once someone chooses Need, Greed players drop out of the race at once (the game does not roll for them), instead of waiting for a number.
- While the numbers land you see your place ("You lead!", "You: #2 of 4"); losing the lead flashes your row red, and a near miss tells you by how much.
- The item header shows the item's type, slot and item level over a glow in its quality color; epic and better items get a longer spin, a double burst and stay longer on screen.
- Between rolls the window shows everyone's luck for the run (average and best roll, a star for the luckiest, a skull for the unluckiest) and, with a price addon, the value of what they won.
- Between rolls the window shows everyone in your group with the items they won and the roll that won them. It opens in dungeons and raids and whenever a roll starts.
- The window matches your UI (EllesmereUI, ElvUI, TukUI or the Blizzard look). It starts right above the chat; drag it anywhere, drag its corner to make it wider, Ctrl + mouse wheel to scale it. It can also be placed in Edit Mode, EllesmereUI Unlock Mode and the ElvUI / TukUI / SpartanUI movers.
- The roll window replaces the roll block in chat: the addon no longer prints rolls in chat, and the game's own roll lines are hidden in every chat tab while the window is on (other loot messages, like items you pick up, stay). The chat tab, layout and "hide my block" options are gone. Group announcements work as before; their Detail option is now under Group chat.
- New commands: `/wwt window` (show / hide, `/wwt window reset` puts it back above the chat) and `/wwt demo` (a sample roll).

## 4.9.2

- Auctionator prices are now found the same way its tooltip finds them (including gear and bags stored under an item-level key).
- Booty Bay Broker prices now use its official price call; TradeSkillMaster is asked the way its API expects.
- Also supported as price sources: AuctionDB, Naowh Forever and Forever Ledger.

## 4.9.1

- Auctionator prices are also looked up by item ID when the link lookup finds nothing (items whose price showed in the tooltip but not in the addon).
- New `/wwt price <item link>`: shows what each price addon says about an item.

## 4.9.0

- New option "Skip items worth less than" (default 20 silver, 0 = off): cheap items are left out of your chat and group announcements. Set it with a slider, by typing a value, or with `/wwt minvalue <silver>`. Needs a price addon.
- Item values now also come from TradeSkillMaster and Booty Bay Broker, not only Auctionator.
- Spammy low-value gems (Black Diamond, Aquamarine and similar) are ignored.

## 4.8.8

- With Auctionator installed, items worth less than 20 silver are now hidden from your chat even when announcing is off (they still appear in the dungeon summary window).

## 4.8.7

- Cheap, spammy drops are no longer shown: Black Diamond, Aquamarine and other low-value gems are ignored.
- With Auctionator installed, items worth less than 20 silver are no longer announced to the group (they still show in your own chat and the summary).

## 4.8.6

- Fixed the dungeon summary listing some players twice (once with their items, once with none) when the loot history wrote the realm after a space.

## 4.8.5

- New entry in the minimap addon menu: click it to open the settings.
- The addon description in the AddOns list is now translated into the game languages.
- Auctionator and GearQuest are declared as optional dependencies, so they load before this addon.

## 4.8.4

- The addon now shows its own icon in the in-game AddOns list.

## 4.8.3

- Loot summary: with the Auctionator addon and scanned prices, each item's auction value shows in its tooltip and the total value at the bottom of the window. A new option "Show item values" turns it off.
- Ninja loot check: when the game has no stats for an item yet, the GearQuest Forever addon's item data is used if that addon is installed.
- The dungeon end detection now uses an own, smaller dungeon book (last boss of each dungeon by fight ID and name; every boss for Ragefire Chasm and The Stockade) instead of data taken from another addon. A boss that is not the last one of a known dungeon never ends the run.
- README: credits for the source of the classic dungeon fight IDs (warcraft.wiki.gg, CC BY-SA 4.0).

## 4.8.2

- Language: the settings, the loot summary window and pop-up and the messages shown to you now follow the game's language (English, German, French, Spanish, Italian, Portuguese, Russian, Korean, Simplified and Traditional Chinese). You can also pick a language in the settings (Language). Messages sent to the group always stay in English.
- Loot summary pop-up: more ways to notice that a dungeon ended: the death message of a boss ("X dies.") now counts too, besides the fight events and the boss creature's death. Fixes the pop-up missing after Sunken Temple, where the game reports Shade of Eranikus under a new fight ID.

## 4.8.1

- Loot summary pop-up: the end of a dungeon is now recognized like Podium does it. A built-in dungeon book knows every boss, so the last boss is found by its fight ID or, when the game reports ID 0 or none (new WoW Forever dungeons), by its name. A dungeon also ends once every required boss is down, and a boss creature's death counts as a kill when the game sends no fight event.
- Ninja loot is now marked with a ninja icon instead of a red X, on the item slot in the loot summary, in the chat block and in the group announcement (the winner's line says "ninja loot" in words).

## 4.8.0

- Loot summary pop-up: the window now slides out of the button, downwards or upwards depending on where there is room on the screen.
- Loot summary pop-up: it now shows the dungeon name and what matters to you (the item you won, with its icon, or how much dropped and how many players).
- Loot summary pop-up: you can move it from Esc > Options > AddOns > Who Won That (Move pop-up button / Reset position), and from the layout editors of Blizzard's Edit Mode, EllesmereUI, ElvUI, TukUI and SpartanUI.
- Ninja loot: a Need roll on an item that is not for the winner's class (armor the class cannot wear, a shield, a bow, gun or wand it cannot use, or a primary stat that is not the class's) is marked in red in the loot summary (pulsing glow, "ninja loot" label, count in the footer) and in the chat block.
- A newer version of the addon is now announced in chat, also from guild members (not only from your group).
- The code is split into modules; Edit Mode support uses the embedded LibEditMode library.

## 4.7.2

- Loot summary pop-up redesigned: dialog-style frame with an icon, a preview of the top winners (class-colored, e.g. Monra x3 - Casandra x2) and a tooltip with everyone. It sits at the top edge of the screen, fades after 25 seconds (longer while hovered); click opens the full window, `/wwt summary` reopens it later.
- `/wwt test` now shows the pop-up (like a real dungeon end) instead of opening the window, and the sample never replaces your last real summary.

## 4.7.1

- Loot summary: at the end of a dungeon a small pulsing button (LOOT SUMMARY) appears instead of the window opening by itself. Click to open, right-click to dismiss, drag to move (position remembered), it disappears after 10 minutes.
- Loot summary: more reliable end-of-dungeon detection (also listens to BOSS_KILL, for dungeons where the boss fight event never fires). A built-in list of last bosses (by boss fight ID, language independent) is checked before the Encounter Journal, and dungeons without a single last boss (Ragefire Chasm, The Stockade) end once every boss is down. WoW Forever's own dungeons no longer end early on a side boss.

## 4.7.0

- New: a loot summary window at the end of a dungeon. One row per player with the items they won (item tiles with tooltip, Shift-click links the item, click a name to whisper), your own row highlighted, a star for the top looter, and a "Details" view with item, winner and roll. Draggable (the position is remembered), Esc closes it.
- It opens after the last boss (or the dungeon completion event, or when you leave the instance), waits for open rolls to finish and never opens during combat.
- Options: Everyone / Only my items / Off. `/wwt summary` reopens the last one, `/wwt test` shows a sample.

## 4.6.10

- Group announcement is clearer: the winner is named with "won by", every raid marker stands before the names it describes, groups are separated by ` // `, rolls are `Name:89`, and there are no Need/Greed/Pass words: `<WWT> [Item] (Boss) - won by {rt2} Winner:94 // {rt6} Second:88, Third:74 // {rt5} Fourth`.
- Fewer double announcements: the player who won the item announces first (after 1-2 s), everyone else only as a fallback (4-7 s) and only if nobody did yet.
- Players with the addon now talk to each other (addon messages, prefix `WWT`): the one who announces tells the group, so the others stay quiet and their own block is settled at once. Without other addon users, or during a boss fight, the old timings apply.
- Your own block waits up to about 10 s for someone else's announcement before it is printed, so a result is no longer shown twice.
- The chat-message fallback now also honours "Hide my block when announced".
- A quiet one-line notice when a group member runs a newer version.
- The "only my wins" announce mode is gone; a saved "mine" becomes "all".

## 4.6.9

- Group announcements write rolls as `Name:89` and use the raid markers alone (no "Need"/"Greed"/"Pass" words): `{star} Winner:93 {greed} / {greed} Second:88 / {pass} Third`.

## 4.6.8

- The result block in your chat now shows the game's own Need (dice), Greed (coin) and Pass icons instead of the words. Off-spec Need gets a small "OS" tag, and the "Passed:" / "Need:" prefixes are gone.
- Group announcements write rolls as `Name:89` instead of `Name 89`.

## 4.6.7

- The addon name in group announcements is now `<Who Won That>` the first time and `<WWT>` after that (angle brackets, so it cannot be mistaken for an item link). The older prefixes are still recognised.
- The "full name once" and "boss line once" state is only marked after the line was really sent, and it starts over with every new group.
- A very long item link plus boss name can no longer push the winner out of the announcement.

## 4.6.6

- Group announcements: the first one of a session starts with "Who Won That:", every later one with the short "WWT:". Both are recognised, so two players with the addon still do not announce the same drop twice.

## 4.6.5

- Nicer group announcement: first names only (no surnames), the winner first with the roll in brackets, then one group per roll type with its marker, separated by `/`: `{star} Winner (Need 83) / {greed} Greed: Second 71, Third 40 / {pass} Pass: Fourth`.

## 4.6.4

- Sturdier: an error from another addon while a result is being printed can no longer stop later results from showing.
- The welcome is only marked as seen once it was shown (a quick /reload after login no longer skips it).
- A roll that finished a moment before a /reload is no longer skipped; small guards against missing event data.

## 4.6.3

- Lighter: the chat filter no longer parses loot messages, loot-history updates are batched (one check per item instead of one per roll), and the group-chat events are only registered while announcements are on.
- Better first run: a short welcome a few seconds after login with a sample block in the chosen chat tab. `/wwt welcome` shows it again.

## 4.6.2

- Same code as 4.6.1, re-released so that the current version is the one on the project page. Loot that does not come from a boss ("Miscellaneous") shows just the item, without "Loot from:".

## 4.6.1

- A group announcement is now ONE chat line (the game accepts a single line of up to 255 characters). Rolls are grouped by type so the type is written once: `{star} Winner WON Greed 93, Second 88 - Need OS: Third 40 - Passed: Fourth`. If the group is too big, the end is cut as "+N more".
- Your own block is now ONE chat message too (one timestamp, nothing can get in between its lines).
- "Loot from: [Boss]" shares the line with the first item of the kill. Loot the game files under "Miscellaneous" (not from a boss) no longer says "Loot from: Miscellaneous"; it just shows the item.
- Players without a roll number (for example Greed when someone rolled Need) are listed on one line per type instead of one line each. The "(You)" tag is gone.
- Rolls are sorted by type first (Need, Need OS, Greed), then by number, so a high Greed no longer sits above a lower Need.
- The addon no longer changes your chat window settings (it used to add the Loot message group to the chosen window). Who Won That does not need Loot enabled anywhere; for a quiet chat turn Loot off in all tabs. A short tip explains this once after the update and in `/wwt help`.
- README and the CurseForge page explain how to choose a good chat window.

## 4.6.0

- Group announcements now post the same structure as your own block: boss line (once per kill), item, winner, everyone's rolls and who passed. They follow the Detail setting and flag impossible Need rolls.
- Raid markers stand in for colors and icons (gold star winner, orange Need, blue Greed, grey moon pass, red X cannot use), because group chat accepts neither color codes nor custom icons.
- Lines go out one at a time with a short pause, from one queue shared by all items, and stop if the game restricts addon chat.
- Detecting "someone already announced this" now works on the first line of a block, so two copies of the same item in one kill are handled correctly, and your own lines are never counted as someone else's.

## 4.5.1

- Fixed: opening the chat window list could permanently change your saved chat window to window 1 when the saved window was not shown at that moment. Your choice is now never overwritten; the main window is used until the saved one is back.
- Old unused entries from test versions are removed from the saved settings file.

## 4.5.0

- Redesigned block: item icon, colored roll types, everyone who passed on one quiet line, the winning number in green.
- Centered title ("Who Won That") with "Loot from: <boss>" under it. With DungeonJournal or AtlasLoot installed the boss name is a link that opens it.
- A Need roll the class cannot use is marked with a red X at the end of the line (also for the winner).
- Group announcements wait a random moment and never repeat a line another player's addon already sent; a result that was announced is not printed again as your own block (option).
- Settings panel reduced to the essentials in two sections: chat window, layout, detail level, announcements and a sample button. Grouping by boss, impossible-Need flags, hiding other loot and class colors are always on.
- The chat window list only offers windows you really have.

## 4.4.2

- A Need roll the player's class cannot use is now marked with a red X at the end of the line (with "can't use" next to it on a wide window). It also applies to the winner.

## 4.4.1

- Group announcements are now polite: they wait a random 2-7 seconds after the roll ends, and nothing is sent if another player's addon already announced the same item and winner.
- New option *Hide my roll block when announced* (on by default, only matters when announcements are on): a result that was announced in group chat is not printed again as your own block.

## 4.4.0

- Group by boss: the boss name is printed once above the items of one kill (option, on by default).
- Impossible Need rolls are flagged in red, e.g. a mage rolling Need on plate. Only armor and shields are checked; weapons and jewelry are never flagged (option, on by default).
- Optional announcement to party/raid chat: off, only my wins, or all results. Off by default; skipped while the game restricts addon chat.

## 4.3.2

- The winner's roll number is now green.

## 4.3.1

- The item line now starts with the addon name ("Who Won That", "WWT" on a narrow window). Can be turned off with the new *Show addon name* option.

## 4.3.0

- New Layout setting (Automatic / Normal / Compact): on a narrow chat window the block uses smaller indents and shortens long names.
- EllesmereUI is no longer declared as a dependency. Class colors still use the EllesmereUI or ClassColors palette when present, and Blizzard's standard class colors otherwise.

## 4.2.1

- The chat window list now shows only windows the player really has (shown or docked). Combat Log, temporary (whisper) windows and unused slots are not offered. A saved window that no longer exists falls back to the main chat window.

## 4.2.0

- Removed the chat configuration commands: all settings live in the settings panel. Remaining commands: `/wwt` (open settings), `/wwt help`, `/wwt test`.

## 4.1.1

- Removed the Transmog option: Transmog rolls are no longer shown or configurable.

## 4.1.0

- `/wwt` now opens the settings panel; `/wwt help` lists the chat commands.
- Settings panel: added Disenchant toggle and buttons for the sample roll and the command list, so everything is available in the UI.

## 4.0.2

- EllesmereUI declared as an optional dependency (its class colors are used when installed).

## 4.0.1

- First public release (packaging and CI fixes on top of 4.0).

## 4.0

- First public release.
- One readable block per loot roll: item, winner with a crown, then every other player's roll.
- Per-type filters (Need / Greed / Pass), winners on/off, hide other loot messages.
- Output goes to a chat window of your choice; other windows are untouched.
- Class-colored names (EllesmereUI colors if installed); player links carry the full Name-Realm.
- Settings panel in Esc > Options > AddOns, plus `/wwt` commands and `/wwt test`.
