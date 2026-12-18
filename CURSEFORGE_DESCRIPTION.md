**Who Won That** puts every loot roll of your group in one small window, so you don't have to dig through chat to see who rolled what.

![The roll window](https://raw.githubusercontent.com/Monratis/WhowonThat/media/images/roll-window.gif)

Made for WoW Forever.

## Screenshots

![Who Won That](https://raw.githubusercontent.com/Monratis/WhowonThat/main/images/01-hero.png)

![Live rolls](https://raw.githubusercontent.com/Monratis/WhowonThat/main/images/02-live.png)

![After the run](https://raw.githubusercontent.com/Monratis/WhowonThat/main/images/03-summary.png)

![Loot Book](https://raw.githubusercontent.com/Monratis/WhowonThat/main/images/04-book.png)

![Smart rolls](https://raw.githubusercontent.com/Monratis/WhowonThat/main/images/05-smart.png)

## What it does

When something drops, the window pops up above your chat. You see the item, who picks Need, Greed or Pass as they pick it, and then the reels spin together and lock in one by one in unpredictable order, keeping the winner a surprise until the last contenders settle. The bars are in class colors and every class has its own little animation when its number comes in.

If anyone needs, greed rolls don't count, so those players are greyed out right away.

You get a warning every time the group leader changes the loot method, the master looter or the loot threshold, and when you join a group that uses Master Loot. Items the master looter puts up in chat show in the window with everyone's /roll, a dice button to roll yourself, and who got it in the end.

When several items are rolled at once, a slim panel sticks to the side of the window with each item and how many players chose Need and Greed. Hover a line to see who picked what, click it to watch that roll right away.

You also see where you stand ("You lead!", "You: #2 of 4"), and if you lose by a point or two, it tells you that too.

Between rolls the window shows who won what so far, with each player's average and best roll for the run. The luckiest one gets a star, the unluckiest a skull. And if a priest needs a plate helm, they get a ninja icon.

While the window is on, the game's own roll lines are hidden from chat, and so is "You receive loot" for an item you won in a roll. Everything else stays. Instead you get one short line per result in the chat tab you have open, only for you: the item, who won it and the roll. Click the item to see its tooltip and watch the roll again.

How long the window stays after a result is up to you (10 seconds by default), or it can stay open until you close it.

## Moving it around

Drag it anywhere, drag the corner to make it wider, Ctrl + mouse wheel to scale it. It also works with Edit Mode and the EllesmereUI, ElvUI, TukUI and SpartanUI movers, and it takes the look of EllesmereUI, ElvUI or TukUI if you use one.

Closed it? `/wwt window` brings it back. Want to see it outside a dungeon? `/wwt demo`.

## Party announcements

Off by default. Turn it on and every result goes to party or raid chat as one short line:

`<WWT> [Item] (Boss) - won by Winner:94 // Second:88, Third:74 // Fourth`

If more people in the group have the addon, only one of them posts it, so there's no spam.

Pick which item qualities get posted (say, only blues and purples), and give raids their own settings - or turn announcements off in raids only.

## Dungeon summary

After the last boss a small button shows up with what you and the others got. Click it for the full list. `/wwt summary` opens the last one again.

**Loot book** (`/wwt book`): a dungeon journal for your own runs. Every dungeon as a picture card (search by dungeon, boss or item, filter by played / favorites / upgrades); every boss with its portrait and what it can drop - hover for the tooltip - who of your groups won it and how often it dropped; with Pawn, the items that would be a 20%+ upgrade for you are marked. Plus your runs of each dungeon - when, how long, with whom - and inside a run who won what, boss by boss. The last 5 runs per dungeon are kept, runs where you won an epic stay for good as starred favorites (click the star to change it). A `/reload` mid-dungeon no longer starts the run from zero.

**Wishlist:** Alt-click an item in the loot book to wish for it. When it drops or its roll starts you get a message on screen, in chat and a sound. A gear in the book's corner opens the settings.

**Auto rolls**: Greed on items below a value you choose (1 gold by default, 0 turns it off), Greed or Pass on items your class would not use. Never Need, and a countdown on the button (20 seconds by default, you set it) lets you pick yourself first. Right-click the button to cancel the countdown.

## Also

- Item prices from Auctionator, TradeSkillMaster, Booty Bay Broker, AuctionDB, Naowh Forever or Forever Ledger, if you have one. Cheap stuff under a limit you set is skipped.
- With Pawn, an item that's an upgrade for you gets Pawn's green arrow and the gain (like +12%) right on the roll buttons.
- Settings > Integrations lists every optional addon it works with, whether it's active, and a link to its CurseForge page.
- English, German, French, Spanish, Italian, Portuguese, Russian, Korean and Chinese.
- `/wwt` opens the settings.

Source and bug reports: https://github.com/Monratis/WhowonThat (MIT)
