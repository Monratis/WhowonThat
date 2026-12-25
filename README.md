<p align="center">
  <img src="logo.webp" alt="Who Won That" width="180" />
</p>

# Who Won That

Turns the flood of group loot roll lines into **a live roll window**: who rolled what, the numbers, and who won.

Made for **WoW Forever** (Midnight engine, Interface `16001`). No other addon needed.

## Features

- **Live roll window** - every roll plays out in a small window: Need / Greed / Pass choices, the winner with a crown as soon as the game decides (click the result in chat to replay it with the numbers spinning in like a slot machine). Several items at once get a slim panel beside the window: each item with its Need / Greed counts, who picked what on hover, and a click shows that roll. Between rolls it lists your group with what everyone won. Opens in dungeons, raids and whenever a roll starts; matches EllesmereUI, ElvUI, TukUI or the Blizzard look. Starts above the chat - drag it anywhere, drag the corner to resize.
- **Rarity finales** - the rarer the item, the more its roll shows, always in its own quality color: grey and white stay quiet, green and blue get a light over the winner and a glowing icon, purple dims the window around the last number, a legendary fades its name in over slow rays. Anybody's roll of 100 gets the game's legendary alert where the "You won" message appears, with a fountain of coins; a roll of 1 gets its grey, cracked opposite, and every further 100 or 1 on the same item takes the alert a level up and adds the name to its list. Apart from these alerts, every effect stays inside the window. With a price addon an expensive item counts its value up and gets the finale of the next rarity.
- **Loot method changes** - a warning every time the group leader changes the loot method, the master looter or the loot threshold.
- **Master Loot** - a warning also when you join a group that uses it, with a click-to-explain link. Items the master looter puts up in chat play out in the roll window: everyone's /roll (any range, e.g. /roll 10), a dice button to roll yourself, and who got it.
- **Roll from the window** - Need, Greed, Disenchant and Pass for every item you can roll on, right at the roll window, in place of the game's roll frames; and when you win, the addon's own loot toast in place of the game's alert. The buttons can be turned off. Alone in a dungeon, where nobody rolls, the same message says what you looted and what it is worth, and the wins window and dungeon summary list it.
- **A quiet chat** - the game's roll lines (who picked Need / Greed / Pass, rolled, won) are hidden in every chat tab while the roll window is on, and so is "You receive loot" for an item you won in a roll; other loot messages stay. Instead you get one short line per result, only for you, in the chat tab you pick (or the one you have open): the item, who won it and the roll. It also works with the roll window switched off. Click the item to see its tooltip and replay the roll in the window.
- **Your timing** - choose how long a result stays before the window fades (10 seconds by default), or turn fading off so it stays until you close it.
- **Class-colored names** (your custom palette if you use one) and a ninja icon on ninja loot: a Need roll on an item that is not for that class (armor or a weapon it can't use, another class's relic, wrong stats); a yellow one when the class could use it but not in the spec the player plays now.
- **Your language** - settings, windows and messages follow the game's language (English, German, French, Spanish, Italian, Portuguese, Russian, Korean, Chinese) or the language you pick in the settings. Messages to the group are always in English.
- **Wishlist** - Alt-click an item in the loot book to wish for it; when it drops or its roll starts you get a message on screen, in chat and a sound.
- **Auto rolls** - Greed on items below a value you set (1 gold by default, 0 turns it off), Greed or Pass on items your class would not use. Never Need; a countdown on the button (20 seconds by default, you set it) lets you pick yourself first, and a right-click on the button cancels it.
- **Optional group announcement** (off by default) - all results to party/raid, next to the roll window; everyone's rolls, winner + Need/Greed, or winner only; skips items another player already posted. You choose which item qualities are posted, and a raid can have its own settings (or none).

## Quick start

1. Install via CurseForge, or copy the `WhoWonThat` folder to `<WoW Forever>\_forever_\Interface\AddOns\`, then restart the game.
2. Type `/wwt demo` to see the roll window and drag it where you like.
3. Type `/wwt` (or Esc > Options > AddOns > Who Won That) for the options.

## Tips

- **Dungeon loot summary:** when a dungeon ends, a small text pop-up shows the dungeon name and what you won (or how much dropped); click it to open that run's page in the Loot Book, where loot is grouped boss by boss (`/wwt summary` opens the summary window for the last run). Choose Everyone / Only my items / Off in the options.
- **Loot book:** `/wwt book` is a dungeon journal for your own runs (including all classic and WoW Forever dungeons): a picture card per dungeon (search by dungeon, boss or item; filter all / played / not played / favorites / upgrades / quests), and per dungeon **Bosses**, **My runs** and **Quests** tabs. Each boss has its portrait and loot table (hover for the tooltip), who won it and how often it dropped; with Pawn, items that are a 20%+ upgrade for you are marked. With **Quest Tracker Pro**, the Quests tab lists every quest of the dungeon by status, cards show open quest counts, and bosses mark quest items they drop for you. The last 5 runs per dungeon are kept; runs where you won an epic are starred favorites and kept for good (click the star to change it). A `/reload` inside a dungeon continues the same run. The minimap button (left-click) opens it; right-click opens the settings.
- **Item values (optional):** with a price addon (Auctionator, TradeSkillMaster, Booty Bay Broker, AuctionDB, Naowh Forever or Forever Ledger), the loot summary shows each item's value in its tooltip and the total at the bottom. The value is the highest of the auction price, the vendor price and - with Enchanting - the auction price of its disenchant materials (bind on pickup items have no auction price). Items worth less than a limit you set (default 20 silver) are left out of the roll window and group announcements.
- **Pawn upgrade arrow:** whenever Pawn is installed, an item that is an upgrade for you shows Pawn's green arrow and the gain (e.g. +12%) on the roll buttons and in the roll window.
- **Works with other addons when installed:** Auctionator, TradeSkillMaster, Booty Bay Broker, AuctionDB, Naowh Forever, Forever Ledger (prices), Pawn (upgrade arrow), GearQuest Forever (item stats for the ninja loot check), Quest Tracker Pro (dungeon quests, quest item markers and tooltips), EllesmereUI / ElvUI / TukUI / SpartanUI (look and movers), Class Colors. Nothing is needed for the addon to work. Settings > Who Won That > Integrations shows which ones are active, with a link to each one's download page.
- Commands: `/wwt` (or the minimap button) the roll window in a dungeon or raid and the settings elsewhere, `/wwt options` settings, `/wwt window` show / hide the roll window (`/wwt window reset` puts it back above the chat), `/wwt demo` every kind of roll one after another (`/wwt demo [poor..legendary] [win] [100] [fail] [tie] [pass] [ml]` just one), `/wwt test` checks roll message recognition and shows the sample windows, `/wwt summary` last dungeon summary, `/wwt book` the loot book, `/wwt help`.

## Development

- `build.ps1` builds `dist/WhoWonThat-v<version>.zip`.
- CurseForge releases are built by the [BigWigs packager](https://github.com/BigWigsMods/packager) from a `v*` tag.
- Changes: [CHANGELOG.md](CHANGELOG.md)

## Credits

- Fight IDs of the classic dungeons: [warcraft.wiki.gg DungeonEncounterID](https://warcraft.wiki.gg/wiki/DungeonEncounterID), licensed [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- The dungeon end detection was shaped by how the Podium addon decides when a run is over.

## License

[MIT](LICENSE)
