-- Who Won That: loot table. What each dungeon boss can drop, so the loot book can show it next to what really
-- dropped in your runs. Written by hand for this addon and cross-checked against what other loot sources list;
-- only item IDs are kept, the game supplies names, icons and quality in the player's language.
local _, ns = ...

local PlainString = ns.PlainString
local Simple = ns.DungeonBook.Simple

-- [dungeon] = { { boss name, npc = NPC ID, look = display ID of its model, level = its level (none: learned in the game), rare = a rare spawn, itemID, ... }, ... } in kill order. The dungeon name is in the DungeonBook
-- form (lowercase letters and spaces, no leading "the"); wings of one dungeon share one entry, except the wings
-- that are separate runs (see WINGS). Boss names are the English ones, as shown when the game has not told us the
-- local name yet.
local LOOT = {
    ["ragefire chasm"] = {
        { "Oggleflint", npc = 11517, look = 11611, level = 16,
            272996, -- Trogg Scepter
            272998, -- Bone Knuckles
            272999, -- Barbaric Crossbow
        },
        { "Taragaman the Hungerer", npc = 11520, look = 7970, level = 16,
            14149, -- Subterranean Cape
            14540, -- Taragaman the Hungerer's Heart
            14145, -- Cursed Felblade
            14148, -- Crystalline Cuffs
        },
        { "Jergosh the Invoker", npc = 11518, look = 11429, level = 16,
            14150, -- Robe of Evocation
            14147, -- Cavedweller Bracers
            14151, -- Chanting Blade
        },
        { "Bazzalan", npc = 11519, look = 2007, level = 16,
            273003, -- Searing Dagger
            273005, -- Satyrskin Cloak
            273007, -- Chasm Walkers
        },
    },
    ["wailing caverns"] = {
        { "Lady Anacondra", npc = 3671, look = 4313, level = 20,
            10412, -- Belt of the Fang
            6446, -- Snakeskin Bag
            5404, -- Serpent's Shoulders
            273088, -- Snake Eye Kaleidoscope
        },
        { "Lord Cobrahn", npc = 3669, look = 4213, level = 20,
            10410, -- Leggings of the Fang
            6460, -- Cobrahn's Grasp
            6465, -- Robe of the Moccasin
        },
        { "Kresh", npc = 3653, look = 5126, level = 20,
            13245, -- Kresh's Back
            6447, -- Worn Turtle Shell Shield
            273084, -- Cloak of Hermitic Bliss
        },
        { "Lord Pythas", npc = 3670, look = 4214, level = 21,
            6473, -- Armor of the Fang
            6472, -- Stinging Viper
            273089, -- Slither Cord
        },
        { "Skum", npc = 3674, look = 4203, level = 21,
            6449, -- Glowing Lizardscale Cloak
            6448, -- Tail Spike
            273137, -- Skum's Bucket
        },
        { "Lord Serpentis", npc = 3673, look = 4215, level = 21,
            10411, -- Footpads of the Fang
            6459, -- Savage Trodders
            5970, -- Serpent Gloves
            6469, -- Venomstrike
        },
        { "Verdan the Everliving", npc = 5775, look = 4256, level = 21,
            6631, -- Living Root
            6629, -- Sporid Cape
            6630, -- Seedcloud Buckler
        },
        { "Mutanus the Devourer", npc = 3654, look = 4088, level = 22,
            6627, -- Mutant Scale Breastplate
            6461, -- Slime-encrusted Pads
            6463, -- Deep Fathom Ring
            10441, -- Glowing Shard
        },
        { "Deviate Faerie Dragon", npc = 5912, look = 1267, level = 20, rare = true,
            5243, -- Firebelcher
            6632, -- Feyscale Cloak
        },
    },
    ["deadmines"] = {
        { "Rhahk'Zor", npc = 644, look = 14403, level = 19,
            5187, -- Rhahk'Zor's Hammer
            872, -- Rockslicer
            273289, -- Ogre Loincloth
        },
        { "Sneed's Shredder", npc = 642, look = 1269, level = 20,
            2169, -- Buzzer Blade
            1937, -- Buzz Saw
            285292, -- Dull Sawblade
        },
        { "Sneed", npc = 643, look = 7125, level = 20,
            5194, -- Taskmaster Axe
            5195, -- Gold-flecked Gloves
            273293, -- Bandsaw Wristbands
        },
        { "Gilnid", npc = 1763, look = 7124, level = 20,
            1156, -- Lavishly Jeweled Ring
            5199, -- Smelting Pants
            273297, -- Goblin Hammer
        },
        { "Mr. Smite", npc = 646, look = 2026, level = 20,
            7230, -- Smite's Mighty Hammer
            5192, -- Thief's Blade
            5196, -- Smite's Reaver
            284715, -- First Mate Band
        },
        { "Captain Greenskin", npc = 647, look = 7113, level = 20,
            5201, -- Emberstone Staff
            5200, -- Impaling Harpoon
            10403, -- Blackened Defias Belt
        },
        { "Edwin VanCleef", npc = 639, look = 2029, level = 21,
            5193, -- Cape of the Brotherhood
            5191, -- Cruel Barb
            10399, -- Blackened Defias Armor
            5202, -- Corsair's Overshirt
            2874, -- An Unsent Letter
        },
        { "Cookie", npc = 645, look = 1305, level = 20,
            5198, -- Cookie's Stirring Rod
            5197, -- Cookie's Tenderizer
            273298, -- Lookie's Spyglass
        },
    },
    ["shadowfang keep"] = {
        { "Rethilgore", npc = 3914, level = 20,
            5254, -- Rugged Spaulders
            273456, -- Cell Keeper's Claws
            273457, -- Sorcerer Collar
        },
        { "Razorclaw the Butcher", npc = 3886, look = 524, level = 22,
            1292, -- Butcher's Cleaver
            6633, -- Butcher's Slicer
            6226, -- Bloody Apron
        },
        { "Baron Silverlaine", npc = 3887, look = 3222, level = 24,
            6321, -- Silverlaine's Family Seal
            6323, -- Baron's Scepter
            273637, -- Blade of Silverlaine
        },
        { "Commander Springvale", npc = 4278, look = 3223, level = 24,
            6320, -- Commander's Crest
            3191, -- Arced War Axe
            273643, -- Worgenbane Talisman
        },
        { "Odo the Blindwatcher", npc = 4279, look = 522, level = 24,
            6318, -- Odo's Ley Staff
            6319, -- Girdle of the Blindwatcher
            273645, -- Blindwatcher's Sight
        },
        { "Fenrus the Devourer", npc = 4274, look = 2352, level = 25,
            6340, -- Fenrus' Hide
            3230, -- Black Wolf Bracers
            273646, -- Half-Eaten Boots
        },
        { "Wolf Master Nandos", npc = 3927, look = 11179, level = 25,
            3748, -- Feline Mantle
            6314, -- Wolfmaster Cape
            273647, -- Worgpelt Leggings
        },
        { "Archmage Arugal", npc = 4275, look = 2353, level = 26,
            6220, -- Meteor Shard
            6324, -- Robes of Arugal
            6392, -- Belt of Arugal
        },
        { "Deathsworn Captain", npc = 3872, look = 3224, level = 25, rare = true,
            6642, -- Phantom Armor
            6641, -- Haunting Blade
        },
    },
    ["stockade"] = {
        { "Targorr the Dread", npc = 1696, look = 517, level = 24,
            273804, -- Executioner Mantle
            273805, -- Blackrock Harness
            273806, -- Dark Horde Band
        },
        { "Kam Deepfury", npc = 1666, look = 825, level = 27,
            2280, -- Kam's Walking Stick
            273807, -- Demolition Girdle
            273808, -- Bridgebreaker Bindings
        },
        { "Hamhock", npc = 1717, look = 3250, level = 28,
            273809, -- Hamhock's Cleaver
            273810, -- Ogre Grips
            273811, -- Repurposed Rack
        },
        { "Dextren Ward", npc = 1663, look = 2149, level = 26,
            273817, -- Graverobber's Shovel
            273819, -- Boneslicer
            273820, -- Nightskulker Ring
        },
        { "Bazil Thredd", npc = 1716, look = 1621, level = 29,
            273824, -- Defias Jailbreakers
            273825, -- Red Wool Cloak
            273827, -- Debt Collector
            273829, -- Concealed Hand Crossbow
        },
    },
    ["blackfathom deeps"] = {
        { "Ghamoo-ra", npc = 4887, look = 5027, level = 25,
            6907, -- Tortoise Armor
            6908, -- Ghamoo-ra's Bind
            273839, -- Spiked Shell Band
        },
        { "Lady Sarevess", npc = 4831, look = 4979, level = 25,
            888, -- Naga Battle Gloves
            3078, -- Naga Heartpiercer
            11121, -- Darkwater Talwar
        },
        { "Gelihast", npc = 6243, look = 1773, level = 26,
            1470, -- Murloc Skin Bag
            6905, -- Reef Axe
            6906, -- Algae Fists
            273840, -- Cursed Murloc Eye
        },
        { "Baron Aquanis", npc = 12876, look = 110, level = 28,
            16782, -- Strange Water Globe
        },
        { "Twilight Lord Kelris", npc = 4832, look = 4939, level = 27,
            1155, -- Rod of the Sleepwalker
            5881, -- Head of Kelris
            6903, -- Gaze Dreamer Pants
            273846, -- Twilight Lord Girdle
        },
        { "Old Serra'kis", npc = 4830, look = 1816, level = 26,
            6901, -- Glowing Thresher Cape
            6902, -- Bands of Serra'kis
            6904, -- Bite of Serra'kis
        },
        { "Aku'mai", npc = 4829, look = 2837, level = 28,
            6909, -- Strike of the Hydra
            6910, -- Leech Pants
            6911, -- Moss Cinch
        },
    },
    ["gnomeregan"] = {
        { "Grubbis", npc = 7361, look = 144378, level = 32,
            9445, -- Grubbis Paws
            274042, -- Skullduggery Belt
            274043, -- Irradiated Shield
        },
        { "Viscous Fallout", npc = 7079, look = 5497, level = 30,
            9453, -- Toxic Revenger
            9452, -- Hydrocane
            9454, -- Acidic Walkers
        },
        { "Electrocutioner 6000", npc = 6235, look = 6915, level = 32,
            9446, -- Electrocutioner Leg
            9447, -- Electrocutioner Lagnut
            9448, -- Spidertank Oilrag
        },
        { "Crowd Pummeler 9-60", npc = 6229, look = 6774, level = 32,
            9449, -- Manual Crowd Pummeler
            9450, -- Gnomebot Operating Boots
            274068, -- Thermaplugg Medal of Honor
        },
        { "Dark Iron Ambassador", npc = 6228, look = 6669, level = 33, rare = true,
            9455, -- Emissary Cuffs
            9456, -- Glass Shooter
            9457, -- Royal Diplomatic Scepter
        },
        { "Mekgineer Thermaplugg", npc = 7800, look = 6980, level = 34,
            9458, -- Thermaplugg's Central Core
            9459, -- Thermaplugg's Left Arm
            9461, -- Charged Gear
            9492, -- Electromagnetic Gigaflux Reactivator
        },
    },
    ["razorfen kraul"] = {
        { "Roogug", npc = 6168, look = 6110, level = 28,
            6841, -- Vial of Phlogiston
            274149, -- Thornweaver Drape
            274152, -- Roogug's Severed Head
            274155, -- Geomancer Headdress
        },
        { "Aggem Thorncurse", npc = 4424, look = 6097, level = 30,
            6681, -- Thornspike
            274158, -- Death Prophet Spine
            274159, -- Thorncursed Grips
        },
        { "Death Speaker Jargba", npc = 4428, look = 4644, level = 30,
            6682, -- Death Speaker Robes
            2816, -- Death Speaker Scepter
            6685, -- Death Speaker Mantle
        },
        { "Overlord Ramtusk", npc = 4420, look = 4652, level = 32,
            6686, -- Tusken Helm
            6687, -- Corpsemaker
            274161, -- Quillord Mail Leggings
        },
        { "Agathelos the Raging", npc = 4422, look = 2450, level = 33,
            6690, -- Ferine Leggings
            6691, -- Swinetusk Shank
            274160, -- Quilrager Throwing Axe
        },
        { "Blind Hunter", npc = 4425, look = 4735, level = 32, rare = true,
            6695, -- Stygian Bone Amulet
            6696, -- Nightstalker Bow
            6697, -- Batwing Mantle
        },
        { "Charlga Razorflank", npc = 4421, look = 4642, level = 33,
            6694, -- Heart of Agamaggan
            6693, -- Agamaggan's Clutch
            6692, -- Pronged Reaver
            17008, -- Small Scroll
            274463, -- Tattered Note
        },
    },
    ["scarlet monastery graveyard"] = {
        { "Interrogator Vishas", npc = 3983, look = 2044, level = 32,
            7682, -- Torturing Poker
            7683, -- Bloody Brass Knuckles
            274290, -- Painwalker Buckler
        },
        { "Bloodmage Thalnos", npc = 4543, look = 11396, level = 34,
            7684, -- Bloodmage Mantle
            7685, -- Orb of the Forgotten Seer
            274291, -- Polished Skullcap
        },
        { "Azshir the Sleepless", npc = 6490, look = 5534, level = 33, rare = true,
            7708, -- Necrotic Wand
            7709, -- Blighted Leggings
            7731, -- Ghostshard Talisman
        },
    },
    ["scarlet monastery library"] = {
        { "Houndmaster Loksey", npc = 3974, look = 2040, level = 34,
            3456, -- Dog Whistle
            7710, -- Loksey's Training Stick
            7756, -- Dog Training Gloves
            274292, -- Houndmaster Boomerang
        },
        { "Arcanist Doan", npc = 6487, look = 5266, level = 37,
            7712, -- Mantle of Doan
            7711, -- Robe of Doan
            7713, -- Illusionary Rod
            7714, -- Hypnotic Blade
            274293, -- Spellsever Crossbow
            274294, -- Library Walkers
        },
    },
    ["scarlet monastery armory"] = {
        { "Herod", npc = 3975, look = 2041, level = 40,
            7717, -- Ravager
            7718, -- Herod's Shoulder
            10330, -- Scarlet Leggings
            7719, -- Raging Berserker's Helm
            274295, -- Band of Crimson Light
        },
    },
    ["scarlet monastery cathedral"] = {
        { "High Inquisitor Fairbanks", npc = 4542, look = 2605, level = 40,
            19507, -- Inquisitor's Shawl
            19508, -- Branded Leather Bracers
            19509, -- Dusty Mail Boots
        },
        { "Scarlet Commander Mograine", npc = 3976, look = 2042, level = 42,
            7723, -- Mograine's Might
            7724, -- Gauntlets of Divinity
            10328, -- Scarlet Chestpiece
            7726, -- Aegis of the Scarlet Commander
            10330, -- Scarlet Leggings
        },
        { "High Inquisitor Whitemane", npc = 3977, look = 2043, level = 42,
            7722, -- Triune Amulet
            7720, -- Whitemane's Chapeau
            7721, -- Hand of Righteousness
        },
    },
    ["razorfen downs"] = {
        { "Tuten'kash", npc = 7355, look = 7845, level = 40,
            10776, -- Silky Spider Cape
            10775, -- Carapace of Tuten'kash
            10777, -- Arachnid Gloves
        },
        { "Mordresh Fire Eye", npc = 7357, look = 8055, level = 39,
            10769, -- Glowing Eye of Mordresh
            10770, -- Mordresh's Lifeless Skull
            10771, -- Deathmage Sash
        },
        { "Glutton", npc = 8567, look = 7864, level = 40,
            10772, -- Glutton's Cleaver
            10774, -- Fleshhide Shoulders
            274385, -- Abomination Chain
        },
        { "Ragglesnout", npc = 7354, look = 11382, level = 40,
            10758, -- X'caliboar
            10767, -- Savage Boar's Guard
            10768, -- Boar Champion's Belt
        },
        { "Amnennar the Coldbringer", npc = 7358, look = 7971, level = 41,
            10761, -- Coldrage Dagger
            10762, -- Robes of the Lich
            10763, -- Icemetal Barbute
            10764, -- Deathchill Armor
            10765, -- Bonefingers
            274381, -- Coldbringer Spine
        },
    },
    ["uldaman"] = {
        { "Revelosh", npc = 6910, look = 5945, level = 40,
            9388, -- Revelosh's Armguards
            9390, -- Revelosh's Gloves
            9387, -- Revelosh's Boots
            9389, -- Revelosh's Spaulders
        },
        { "Ironaya", npc = 7228, look = 6089, level = 40,
            9409, -- Ironaya's Bracers
            9407, -- Stoneweaver Leggings
            9408, -- Ironshod Bludgeon
            274484, -- Axe of Inevitable Ruin
        },
        { "Obsidian Sentinel", npc = 7023, look = 5285, level = 42,
            274425, -- White Obsidian Wand
            274428, -- Dark Golem Breastplate
            274430, -- Rock Sentinel Slicer
            274485, -- Axe of Lingering Dread
        },
        { "Ancient Stone Keeper", npc = 7206, look = 10798, level = 44,
            9410, -- Cragfists
            9411, -- Rockshard Pauldrons
            274431, -- Sandstorm Staff
        },
        { "Galgann Firehammer", npc = 7291, look = 6059, level = 45,
            9419, -- Galgann's Firehammer
            9412, -- Galgann's Fireblaster
            11310, -- Flameseer Mantle
            11311, -- Emberscale Cape
        },
        { "Grimlok", npc = 4854, look = 11165, level = 45,
            9416, -- Grimlok's Charge
            9415, -- Grimlok's Tribal Vestments
            9414, -- Oilskin Leggings
        },
        { "Archaedas", npc = 2748, look = 5988, level = 47,
            9413, -- The Rockpounder
            11118, -- Archaedic Stone
            9418, -- Stoneslayer
            274432, -- Stone Keeper Spire
        },
    },
    ["zulfarrak"] = {
        { "Antu'sul", npc = 8127, look = 7353, level = 48,
            9379, -- Sang'thraze the Deflector
            9639, -- The Hand of Antu'sul
            9640, -- Vice Grips
            9641, -- Lifeblood Amulet
        },
        { "Theka the Martyr", npc = 7272, look = 6696, level = 46,
            274638, -- Sandfury Pauldrons
            274639, -- Sacrificial Chain Vest
            274641, -- Theka's Last Breath
        },
        { "Witch Doctor Zum'rah", npc = 7271, look = 6434, level = 46,
            18082, -- Zum'rah's Vexing Cane
            18083, -- Jumanza Grips
            274642, -- Blood Ritual Ring
        },
        { "Hydromancer Velratha", npc = 7795, look = 6685, level = 46,
            274651, -- Zealot Plate
            274652, -- Wall of Water
            274653, -- Deep Ritual Girdle
        },
        { "Shadowpriest Sezz'ziz", npc = 7275, look = 6441, level = 47,
            9473, -- Jinxed Hoodoo Skin
            9474, -- Jinxed Hoodoo Kilt
            9470, -- Bad Mojo Mask
            9475, -- Diabolic Skiver
        },
        { "Chief Ukorz Sandscalp", npc = 7267, look = 6439, level = 48,
            9478, -- Ripsaw
            9476, -- Big Bad Pauldrons
            9479, -- Embrace of the Lycan
            9477, -- The Chief's Enforcer
            11086, -- Jang'thraze the Protector
        },
        { "Gahz'rilla", npc = 7273, look = 7271, level = 46,
            9467, -- Gahz'rilla Fang
            9469, -- Gahz'rilla Scale Armor
            274657, -- Hydra Leather Legs
        },
    },
    ["maraudon"] = {
        { "Noxxion", npc = 13282, look = 11172, level = 48,
            17746, -- Noxxion's Shackles
            17744, -- Heart of Noxxion
            17745, -- Noxious Shooter
        },
        { "Razorlash", npc = 12258, look = 12389, level = 48,
            17750, -- Chloromesh Girdle
            17747, -- Razorlash Root
            17748, -- Vinerot Sandals
            17749, -- Phytoskin Spaulders
            17751, -- Brusslehide Leggings
        },
        { "Lord Vyletongue", npc = 12236, look = 12334, level = 47,
            17754, -- Infernal Trickster Leggings
            17755, -- Satyrmane Sash
            17752, -- Satyr's Lash
            275864, -- Putridus Wall
        },
        { "Celebras the Cursed", npc = 12225, look = 12350, level = 49,
            17740, -- Soothsayer's Headdress
            17738, -- Claw of Celebras
            17739, -- Grovekeeper's Drape
        },
        { "Landslide", npc = 12203, look = 12293, level = 50,
            17736, -- Rockgrip Gauntlets
            17737, -- Cloud Stone
            17734, -- Helm of the Mountain
            17943, -- Fist of Stone
        },
        { "Tinkerer Gizlock", npc = 13601, look = 7125, level = 50,
            17718, -- Gizlock's Hypertech Buckler
            17717, -- Megashot Rifle
            17719, -- Inventor's Focal Sword
        },
        { "Rotgrip", npc = 13596, look = 13589, level = 50,
            17728, -- Albino Crocscale Boots
            17730, -- Gatorbite Axe
            17732, -- Rotgrip Mantle
        },
        { "Princess Theradras", npc = 12201, look = 12292, level = 51,
            17713, -- Blackstone Ring
            17710, -- Charstone Dirk
            17711, -- Elemental Rockridge Leggings
            17715, -- Eye of Theradras
            17714, -- Bracers of the Stone Princess
        },
    },
    ["sunken temple"] = {
        { "Atal'alarion", npc = 8580, look = 7873, level = 50,
            10800, -- Darkwater Bracers
            10798, -- Atal'alarion's Tusk Ring
            10799, -- Headspike
        },
        { "Jammal'an the Prophet", npc = 5710, look = 6708, level = 54,
            10808, -- Gloves of the Atal'ai Prophet
            10807, -- Kilt of the Atal'ai Prophet
            10806, -- Vestments of the Atal'ai Prophet
        },
        { "Ogom the Wretched", npc = 5711, look = 6709, level = 53,
            10803, -- Blade of the Wretched
            10804, -- Fist of the Damned
            10805, -- Eater of the Dead
        },
        { "Shade of Eranikus", npc = 5709, look = 7806, level = 55,
            10454, -- Essence of Eranikus
            10835, -- Crest of Supremacy
            10829, -- Dragon's Eye
        },
    },
    ["blackrock depths"] = {
        { "Lord Roccor", npc = 9025, look = 5781, level = 51,
            11630, -- Rockshard Pellets
            11631, -- Stoneshell Guard
            11632, -- Earthslag Shoulders
            22234, -- Mantle of Lost Hope
            22397, -- Idol of Ferocity
        },
        { "High Interrogator Gerstahn", npc = 9018, look = 8761, level = 52,
            11624, -- Kentic Amice
            11625, -- Enthralled Sphere
            11626, -- Blackveil Cape
            22240, -- Greaves of Withering Despair
        },
        { "Houndmaster Grebmar", npc = 9319, look = 9212, level = 52,
            11629, -- Houndmaster's Rifle
            11623, -- Spritecaster Cape
            11627, -- Fleetfoot Greaves
            11628, -- Houndmaster's Bow
        },
        { "Lord Incendius", npc = 9017, look = 1204, level = 55,
            11767, -- Emberplate Armguards
            11764, -- Cinderhide Armsplints
            11765, -- Pyremail Wristguards
            11766, -- Flameweave Cuffs
        },
        { "Bael'Gar", npc = 9016, look = 12162, level = 54,
            11802, -- Lavacrest Leggings
            11803, -- Force of Magma
            11805, -- Rubidium Hammer
            11807, -- Sash of the Burning Heart
        },
        { "General Angerforge", npc = 9033, look = 8756, level = 57,
            11816, -- Angerforge's Battle Axe
            11810, -- Force of Will
            11817, -- Lord General's Sword
            11820, -- Royal Decorated Armor
            11821, -- Warstrife Leggings
        },
        { "Golem Lord Argelmach", npc = 8983, look = 8759, level = 57,
            11669, -- Naglering
            11819, -- Second Wind
            11822, -- Omnicast Boots
            11823, -- Luminary Kilt
            273127, -- Golem Heart
        },
        { "Hurley Blackbreath", npc = 9537, look = 8658, level = 55,
            11735, -- Ragefury Eyepatch
            18043, -- Coal Miner Boots
            18044, -- Hurley's Tankard
            22275, -- Firemoss Boots
        },
        { "Phalanx", npc = 9502, look = 8177, level = 55,
            11744, -- Bloodfist
            11745, -- Fists of Phalanx
            22212, -- Golem Fitted Pauldrons
            276879, -- Backroom Bulwark
        },
        { "Plugger Spazzring", npc = 9499, look = 8652, level = 55,
            12791, -- Barman Shanker
            12793, -- Mixologist's Tunic
            276877, -- Brewmancer Nightcap
        },
        { "Ambassador Flamelash", npc = 9156, look = 8329, level = 57,
            11808, -- Circle of Flame
            11809, -- Flame Wrath
            11812, -- Cape of the Fire Salamander
            11814, -- Molten Fists
            11832, -- Burst of Knowledge
        },
        { "Magmus", npc = 9938, look = 12162, level = 57,
            11746, -- Golem Skull Helm
            11935, -- Magmus Stone
            22208, -- Lavastone Hammer
            22395, -- Totem of Rage
            22400, -- Libram of Truth
            277129, -- Fragment of the Firelands
        },
        { "Emperor Dagran Thaurissan", npc = 9019, look = 8807, level = 59,
            11815, -- Hand of Justice
            11930, -- The Emperor's New Cape
            11933, -- Imperial Jewel
            11684, -- Ironfoe
            11924, -- Robes of the Royal Crown
            11928, -- Thaurissan's Royal Scepter
            11931, -- Dreadforge Retaliator
            11932, -- Guiding Stave of Wisdom
            11934, -- Emperor's Seal
            22204, -- Wristguards of Renown
            22207, -- Sash of the Grand Hunt
        },
    },
    ["lower blackrock spire"] = {
        { "Highlord Omokk", npc = 9196, look = 11565, level = 59,
            12534, -- Omokk's Head
            12336, -- Gemstone of Spirestone
            13166, -- Slamshot Shoulders
            13167, -- Fist of Omokk
            13168, -- Plate of the Shaman King
            13169, -- Tressermane Leggings
            13170, -- Skyshroud Leggings
            16670, -- Boots of Elements
        },
        { "Shadow Hunter Vosh'gajin", npc = 9236, look = 9732, level = 58,
            13352, -- Vosh'gajin's Snakestone
            12626, -- Funeral Cuffs
            12651, -- Blackcrow
            12653, -- Riphook
            12654, -- Doomshot
            13255, -- Trueaim Gauntlets
            13257, -- Demonic Runed Spaulders
            16712, -- Shadowcraft Gloves
        },
        { "War Master Voone", npc = 9237, look = 9733, level = 58,
            12335, -- Gemstone of Smolderthorn
            12582, -- Keris of Zul'Serak
            13173, -- Flightblade Throwing Axe
            13177, -- Talisman of Evasion
            13179, -- Brazecore Armguards
            16676, -- Beaststalker's Gloves
            22231, -- Kayser's Boots of Precision
        },
        { "Mother Smolderweb", npc = 10596, look = 9929, level = 59,
            13213, -- Smolderweb's Eye
            13183, -- Venomspitter
            13244, -- Gilded Gauntlets
            16715, -- Wildheart Boots
        },
        { "Urok Doomhowl", npc = 10584, look = 11583, level = 60, rare = true,
            13178, -- Rosewine Circle
            13258, -- Slaghide Gauntlets
            13259, -- Ribsteel Footguards
            22232, -- Marksman's Girdle
        },
        { "Quartermaster Zigris", npc = 9736, look = 9738, level = 59, rare = true,
            13252, -- Cloudrunner Girdle
            13253, -- Hands of Power
        },
        { "Halycon", npc = 10220, look = 9567, level = 59,
            13212, -- Halycon's Spiked Collar
            13210, -- Pads of the Dread Wolf
            13211, -- Slashclaw Bracers
            22313, -- Ironweave Bracers
        },
        { "Gizrul the Slavener", npc = 10268, look = 9564, level = 60,
            13205, -- Rhombeard Protector
            13206, -- Wolfshear Leggings
            13208, -- Bleak Howler Armguards
            16718, -- Wildheart Spaulders
        },
        { "Overlord Wyrmthalak", npc = 9568, look = 8711, level = 60,
            12337, -- Gemstone of Bloodaxe
            13143, -- Mark of the Dragon Lord
            13161, -- Trindlehaven Staff
            13162, -- Reiver Claws
            13163, -- Relentless Scythe
            16679, -- Beaststalker's Mantle
            22321, -- Heart of Wyrmthalak
        },
    },
    ["upper blackrock spire"] = {
        { "Pyroguard Emberseer", npc = 9816, look = 143803, level = 60,
            12905, -- Wildfire Cape
            12926, -- Flaming Band
            12927, -- Truestrike Shoulders
            12929, -- Emberfury Talisman
            16672, -- Gauntlets of Elements
        },
        { "Warchief Rend Blackhand", npc = 10429, look = 9778, level = 62,
            12940, -- Dal'Rend's Sacred Charge
            12939, -- Dal'Rend's Tribal Guardian
            12583, -- Blackhand Doomsaw
            12587, -- Eye of Rend
            12590, -- Felstriker
            12935, -- Warmaster Legguards
            12936, -- Battleborn Armbraces
            16733, -- Spaulders of Valor
            18102, -- Dragonrider Boots
            18103, -- Band of Rumination
            18104, -- Feralsurge Girdle
            22247, -- Faith Healer's Boots
        },
        { "The Beast", npc = 10430, look = 10193, level = 62,
            12709, -- Finkle's Skinner
            12963, -- Blademaster Leggings
            12964, -- Tristam Legguards
            12965, -- Spiritshroud Leggings
            12966, -- Blackmist Armguards
            12967, -- Bloodmoon Cloak
            12968, -- Frostweaver Cape
            12969, -- Seeping Willow
            16729, -- Lightforge Spaulders
            22311, -- Ironweave Boots
        },
        { "General Drakkisath", npc = 10363, look = 10115, level = 62,
            12592, -- Blackblade of Shahram
            12602, -- Draconian Deflector
            13098, -- Painweaver Band
            13141, -- Tooth of Gnarr
            13142, -- Brigam Girdle
            16666, -- Vest of Elements
            16674, -- Beaststalker's Tunic
            16688, -- Magister's Robes
            16690, -- Devout Robe
            16700, -- Dreadmist Robe
            16706, -- Wildheart Vest
            16721, -- Shadowcraft Tunic
            16726, -- Lightforge Breastplate
            16730, -- Breastplate of Valor
            22253, -- Tome of the Lost
            22267, -- Spellweaver's Turban
            22268, -- Draconic Infused Emblem
            22269, -- Shadow Prowler's Cloak
        },
    },
    ["dire maul east"] = {
        { "Lethtendris", npc = 14327, look = 14378, level = 57,
            18301, -- Lethtendris's Wand
            18302, -- Band of Vigor
            18311, -- Quel'dorai Channeling Rod
            18325, -- Felhide Cap
        },
        { "Hydrospawn", npc = 13280, look = 5489, level = 57,
            18305, -- Breakwater Legguards
            18307, -- Riptide Shoes
            18317, -- Tempest Talisman
            18322, -- Waterspout Boots
            18324, -- Waveslicer
        },
        { "Zevrim Thornhoof", npc = 11490, look = 11335, level = 57,
            18306, -- Gloves of Shadowy Mist
            18308, -- Clever Hat
            18313, -- Helm of Awareness
            18319, -- Fervent Helm
            18323, -- Satyr's Bow
        },
        { "Alzzin the Wildshaper", npc = 11492, look = 14416, level = 58,
            18315, -- Ring of Demonic Potency
            18312, -- Energized Chestplate
            18309, -- Gloves of Restoration
            18310, -- Fiendish Machete
            18314, -- Ring of Demonic Guile
            18318, -- Merciful Greaves
            18321, -- Energetic Rod
            18326, -- Razor Gauntlets
            18327, -- Whipvine Cord
            18328, -- Shadewood Cloak
        },
    },
    ["dire maul west"] = {
        { "Tendris Warpwood", npc = 11489, look = 14383, level = 60,
            18393, -- Warpwood Binding
            18352, -- Petrified Bark Shield
            18353, -- Stoneflower Staff
            18390, -- Tanglemoss Leggings
        },
        { "Illyanna Ravenoak", npc = 11488, look = 11270, level = 60,
            18347, -- Well Balanced Axe
            18349, -- Gauntlets of Accuracy
            18383, -- Force Imbued Gauntlets
            18386, -- Padre's Trousers
        },
        { "Magister Kalendris", npc = 11487, look = 14384, level = 60,
            18350, -- Amplifying Cloak
            18351, -- Magically Sealed Bracers
            18371, -- Mindtap Talisman
            18374, -- Flamescarred Shoulders
            18397, -- Elder Magus Pendant
        },
        { "Immol'thar", npc = 11496, look = 14173, level = 61,
            18370, -- Vigilance Charm
            18372, -- Blade of the New Moon
            18377, -- Quickdraw Gloves
            18379, -- Odious Greaves
            18381, -- Evil Eye Pendant
            18384, -- Bile-etched Spaulders
            18385, -- Robe of Everlasting Night
            18389, -- Cloak of the Cosmos
            18391, -- Eyestalk Cord
            18394, -- Demon Howl Wristguards
        },
        { "Prince Tortheldrin", npc = 11486, look = 11256, level = 61,
            18373, -- Chestplate of Tranquility
            18375, -- Bracers of the Eclipse
            18376, -- Timeworn Mace
            18378, -- Silvermoon Leggings
            18380, -- Eldritch Reinforced Legplates
            18382, -- Fluctuating Cloak
            18388, -- Stoneshatter
            18392, -- Distracting Dagger
            18395, -- Emerald Flame Ring
            18396, -- Mind Carver
        },
    },
    ["dire maul north"] = {
        { "Stomper Kreeg", npc = 14322, look = 11545, level = 59,
            18425, -- Kreeg's Mug
        },
        { "Guard Fengus", npc = 14321, look = 11561, level = 59,
            18450, -- Robe of Combustion
            18451, -- Hyena Hide Belt
            18458, -- Modest Armguards
            18459, -- Gallant's Wristguards
            18460, -- Unsophisticated Hand Cannon
            18462, -- Jagged Bone Fist
            18463, -- Ogre Pocket Knife
            18464, -- Gordok Nose Ring
        },
        { "Captain Kromcrush", npc = 14325, look = 11564, level = 61,
            18503, -- Kromcrush's Chestplate
            18502, -- Monstrous Glaive
            18505, -- Mugger's Belt
            18507, -- Boots of the Full Moon
        },
        { "King Gordok", npc = 11501, look = 11583, level = 62,
            18520, -- Barbarous Blade
            18521, -- Grimy Metal Boots
            18522, -- Band of the Ogre King
            18523, -- Brightly Glowing Stone
            18524, -- Leggings of Destruction
            18525, -- Bracers of Prosperity
            18526, -- Crown of the Ogre King
            18527, -- Harmonious Gauntlets
        },
    },
    ["scholomance"] = {
        { "Kirtonos the Herald", npc = 10506, look = 143673, level = 60,
            13955, -- Stoneform Shoulders
            13956, -- Clutch of Andros
            13957, -- Gargoyle Slashers
            13960, -- Heart of the Fiend
            13967, -- Windreaver Greaves
            13969, -- Loomguard Armbraces
            13983, -- Gravestone War Axe
            14024, -- Frightalon
            16734, -- Boots of Valor
        },
        { "Jandice Barov", npc = 10503, look = 11073, level = 61,
            14541, -- Barovian Family Sword
            14545, -- Ghostloom Leggings
            14548, -- Royal Cap Spaulders
            16701, -- Dreadmist Mantle
            18689, -- Phantasmal Cloak
            18690, -- Wraithplate Leggings
            22394, -- Staff of Metanoia
        },
        { "Rattlegore", npc = 11622, look = 12073, level = 61,
            14528, -- Rattlecage Buckler
            14531, -- Frightskull Shaft
            14537, -- Corpselight Greaves
            14538, -- Deadwalker Mantle
            14539, -- Bone Ring Helm
            16711, -- Shadowcraft Boots
            18686, -- Bone Golem Shoulders
        },
        { "Ras Frostwhisper", npc = 10508, look = 7919, level = 62,
            14487, -- Bonechill Hammer
            13314, -- Alanna's Embrace
        },
        { "Doctor Theolen Krastinov", npc = 11261, look = 10901, level = 60,
            14617, -- Sawbones Shirt
            16684, -- Magister's Gloves
        },
        { "Lorekeeper Polkelt", npc = 10901, look = 11492, level = 60,
            16705, -- Dreadmist Wraps
        },
        { "Darkmaster Gandling", npc = 1853, look = 11070, level = 61,
            13937, -- Headmaster's Charge
            13398, -- Boots of the Shrieker
            13938, -- Bonecreeper Stylus
            13944, -- Tombstone Breastplate
            13951, -- Vigorsteel Vambraces
            13953, -- Silent Fang
            13964, -- Witchblade
            16667, -- Coif of Elements
            16677, -- Beaststalker's Cap
            16686, -- Magister's Crown
            16693, -- Devout Crown
            16698, -- Dreadmist Mask
            16707, -- Shadowcraft Cap
            16720, -- Wildheart Cowl
            16727, -- Lightforge Helm
            16731, -- Helm of Valor
            22433, -- Don Mauricio's Band of Domination
        },
    },
    ["stratholme main gate"] = {
        { "The Unforgiven", npc = 10516, look = 10771, level = 57,
            13404, -- Mask of the Unforgiven
            13405, -- Wailing Nightbane Pauldrons
            13408, -- Soul Breaker
            13409, -- Tearfall Bracers
        },
        { "Timmy the Cruel", npc = 10808, look = 571, level = 58, rare = true,
            13402, -- Timmy's Galoshes
            13400, -- Vambraces of the Sadist
            13401, -- The Cruel Hand of Timmy
            13403, -- Grimgore Noose
            16724, -- Lightforge Gauntlets
        },
        { "Cannon Master Willey", npc = 10997, look = 10674, level = 60,
            13382, -- Cannonball Runner
            13377, -- Miniature Cannon Balls
            13380, -- Willey's Portable Howitzer
            13381, -- Master Cannoneer Boots
            16708, -- Shadowcraft Spaulders
            18721, -- Barrage Girdle
            22403, -- Diana's Pearl Necklace
            22404, -- Willey's Back Scratcher
            22405, -- Mantle of the Scarlet Crusade
            22406, -- Redemption
            22407, -- Helm of the New Moon
        },
        { "Archivist Galford", npc = 10811, look = 10544, level = 60,
            13385, -- Tome of Knowledge
            13386, -- Archivist Cape
            13387, -- Foresight Girdle
            16692, -- Devout Gloves
            18716, -- Ash Covered Boots
        },
        { "Balnazzar", npc = 10813, look = 10691, level = 62,
            12103, -- Star of Mystaria
            13348, -- Demonshear
            13353, -- Book of the Dead
            13358, -- Wyrmtongue Shoulders
            13359, -- Crown of Tyranny
            13360, -- Gift of the Elven Magi
            13369, -- Fire Striders
            16725, -- Lightforge Boots
            18717, -- Hammer of the Grand Crusader
            18718, -- Grand Crusader's Helm
            18720, -- Shroud of the Nathrezim
        },
    },
    ["stratholme service entrance"] = {
        { "Baroness Anastari", npc = 10436, look = 10698, level = 59,
            18728, -- Anastari Heirloom
            13514, -- Wail of the Banshee
            13534, -- Banshee Finger
            13535, -- Coldtouch Phantom Wraps
            13537, -- Chillhide Bracers
            13538, -- Windshrieker Pauldrons
            13539, -- Banshee's Touch
            16704, -- Dreadmist Sandals
            18729, -- Screeching Bow
            18730, -- Shadowy Laced Handwraps
        },
        { "Nerub'enkan", npc = 10437, look = 9793, level = 60,
            13508, -- Eye of Arachnida
            13529, -- Husk of Nerub'enkan
            13530, -- Fangdrip Runners
            13531, -- Crypt Stalker Leggings
            13532, -- Darkspinner Claws
            13533, -- Acid-etched Pauldrons
            16675, -- Beaststalker's Boots
            18738, -- Carapace Spine Crossbow
            18739, -- Chitinous Plate Legguards
            18740, -- Thuzadin Sash
        },
        { "Maleki the Pallid", npc = 10438, look = 10546, level = 61,
            18735, -- Maleki's Footwraps
            13524, -- Skull of Burning Shadows
            13525, -- Darkbind Fingers
            13526, -- Flamescarred Girdle
            13527, -- Lavawalker Greaves
            13528, -- Twilight Void Bracers
            16691, -- Devout Sandals
            18734, -- Pale Moon Cloak
            18737, -- Bone Slicing Hatchet
        },
        { "Magistrate Barthilas", npc = 10435, look = 10433, level = 58,
            13376, -- Royal Tribunal Cloak
            18722, -- Death Grips
            18725, -- Peacemaker
            18726, -- Magistrate's Cuffs
            18727, -- Crimson Felt Hat
            23198, -- Idol of Brutality
        },
        { "Ramstein the Gorger", npc = 10439, look = 12818, level = 61,
            13515, -- Ramstein's Lightning Bolts
            13372, -- Slavedriver's Cane
            13373, -- Band of Flesh
            13374, -- Soulstealer Mantle
            13375, -- Crest of Retribution
            16737, -- Gauntlets of Valor
            18723, -- Animated Chain Necklace
        },
        { "Baron Rivendare", npc = 10440, look = 10729, level = 62,
            13335, -- Deathcharger's Reins
            13505, -- Runeblade of Baron Rivendare
            13251, -- Head of Baron Rivendare
            13340, -- Cape of the Black Baron
            13344, -- Dracorian Gauntlets
            13345, -- Seal of Rivendare
            13346, -- Robes of the Exalted
            13349, -- Scepter of the Unholy
            13361, -- Skullforge Reaver
            13368, -- Bonescraper
            16668, -- Kilt of Elements
            16678, -- Beaststalker's Pants
            16687, -- Magister's Leggings
            16694, -- Devout Skirt
            16699, -- Dreadmist Leggings
            16709, -- Shadowcraft Pants
            16719, -- Wildheart Kilt
            16728, -- Lightforge Legplates
            16732, -- Legplates of Valor
            22408, -- Ritssyn's Wand of Bad Mojo
            22409, -- Tunic of the Crescent Moon
            22410, -- Gauntlets of Deftness
            22411, -- Helm of the Executioner
            22412, -- Thuzadin Mantle
        },
    },
    ["hall of thanes"] = { -- WoW Forever
        { "Faldrim Anvilmar", npc = 261306, level = 16,
            270227, -- Ephemeral Choker
            271096, -- Aetherwisp Bracers
            271097, -- Spiritwraith Drape
        },
        { "Magmatus", npc = 261316, level = 16,
            270230, -- Kindlegem Girdle
            270231, -- Flamefist Grips
            271095, -- Fang of Magmatus
        },
        { "Plunder", npc = 261311, level = 16,
            270228, -- Golemheart Stave
            271098, -- Golemguard Chest
            270229, -- Treads of the Protector Golem
        },
        { "Durgen Dirgehammer", npc = 261319, level = 16,
            270256, -- Durgen's Crescent Axe
            270260, -- Direhammer Leggings
            270261, -- Robes of the Disgraced Thane
            274286, -- Durgen Dirgehammer's Head
        },
    },
    ["ruins of lordaeron"] = { -- WoW Forever
        { "The Baron", npc = 250660, level = 17,
            271204, -- Meathook Slicer
            271205, -- Abomination Bones
            271206, -- Leftover Abomination Skin
        },
        { "Witherfang", npc = 250483, level = 17,
            271201, -- Atrophic Girdle
            271202, -- Witherbite Bracers
            271203, -- Segmented Spider Leg
        },
        { "Viktor the Vile", npc = 256035, level = 19,
            271211, -- Vilewalkers
            271212, -- Bloodied Chestwraps
            271218, -- Vileblood Scimitar
        },
        { "The Abandoned", npc = 250631, level = 18,
            271207, -- Rotmender's Leggings
            271208, -- Grip of Fear
            271216, -- Scepter of the Abandoned
        },
        { "Bjork", npc = 256097, level = 19,
            271209, -- Bonerust Leggings
            271210, -- Tuskwrap Belt
            271217, -- Corpse Chopper
        },
        { "Rath'mael", npc = 250657, level = 20,
            271213, -- Mirror of Rath'mael
            271214, -- Rotmender's Treads
            271215, -- Coldspire Staff
            273085, -- Blueprint: Fermenter
        },
        { "Lordaeron Captain", npc = 255699, level = 19, rare = true,
            6641, -- Haunting Blade
            6642, -- Phantom Armor
        },
    },
    ["excavation site wetlands"] = { -- WoW Forever
        { "Saltspine", npc = 260322, level = 28,
            273024, -- Glinteye Slippers
            273022, -- Supple Bellyskin Leggings
            273023, -- Saltscale Girdle
        },
        { "Shadetooth", npc = 260325, level = 29,
            273025, -- Raptorclaw Greaves
            273026, -- Garb of Florid Feathers
            273027, -- Raptor's Gaze
            273106, -- Blueprint: Greenhouse
        },
        { "Relic Guardian", npc = 260326, level = 31,
            273028, -- Reliquary Mantle
            273029, -- Golemsight Long Gun
            273030, -- Ring of Power Regulation
            270866, -- Titan Relic
            273097, -- Blueprint: Rock Garden
        },
    },
    ["city of dalaran"] = { -- WoW Forever
        { "Atrexis the Grave Knight", npc = 247126, level = 29,
            273032, -- Bonebinder's Signet
            273036, -- Graveweave Bindings
            273033, -- Gravespike Repeater
        },
        { "Arcane Anomaly", npc = 245999, level = 30,
            273034, -- Ephemeral Grips
            273031, -- Runemender's Seal
            273035, -- Mana-Warped Chain Shirt
        },
        { "Fel Ancient", npc = 246003, level = 32,
            273037, -- Felbough Arm
            273039, -- Blightleaf Rope
            273038, -- Garb of Fallen Felbark
        },
        { "Unstable Sentinel", npc = 246017, level = 31,
            273046, -- Guardian's Dualblade
            273047, -- Unstable Crystalline Shoulderpads
            273048, -- Refractory Scaleguards
            273099, -- Blueprint: Spinning Wheel
        },
        { "Mana Devourer", npc = 246008, level = 31,
            273041, -- Slitherwrap Girdle
            273040, -- Spine of the Devourer
            273042, -- Manascale Treads
        },
        { "Arcanic Enigma", npc = 246016, level = 30,
            273045, -- Drape of Shifting Energy
            273044, -- Violet Sorcerer's Robes
            273043, -- Wand of Mana Concentration
        },
        { "Lyn the Ignored", npc = 247032, rare = true,
            273055, -- Bonepile Gaze
            273054, -- Cartilage Shapers
            273053, -- Tendonscraper Dagger
        },
        { "Shade of the Archmage", npc = 246020, level = 33,
            273052, -- Ponderous Orb
            273049, -- Archmagister's Faceted Pendant
            273051, -- Violet Sorcerer's Mantle
            273103, -- Blueprint: Arcane Salvager
        },
    },
    ["drowned city"] = { -- WoW Forever
        { "Zul'Alai", npc = 258905, rare = true,
            274598, -- Bloodslash Axe
            274599, -- Oathbound Bracers
            274600, -- Berserker Shackles
        },
        { "Var'Taka", npc = 258924, rare = true,
            274601, -- Harpoon of Command
            274602, -- Brinebelly Leggings
            274613, -- Priestess Cloak
        },
        { "Captain Dreadrise", npc = 260042, rare = true,
            274603, -- Dreadfrost Saber
            274604, -- Frosty Blunderbuss
            274605, -- Briny Sash
        },
        { "Deathless Marrow", npc = 260202, rare = true,
            274606, -- Bloodspine Staff
            274607, -- Viscera Spaulders
            274614, -- Knucklebone Ring
            276894, -- Ancient Gurubashi Idol
        },
        { "Gill", npc = 264177, rare = true,
            286646, -- Gill's Gills
            286649, -- Tidebound Dagger
        },
        { "Umbra", npc = 264172, rare = true,
            286662, -- Deep-Dweller's Grips
            286658, -- Umbral Scaled Belt
        },
        { "\"Pyromancer\" Braxton", npc = 260468,
            286650, -- Pyromancer's Baton
            286651, -- Flamestarter's Signet
        },
        { "Min'loth the Serpent", npc = 260243, rare = true,
            274608, -- Maw of Min'loth
            274609, -- Serpentbane Crown
            274610, -- Ritual-Binder's Gloves
        },
    },
    ["kroldok stronghold"] = { -- WoW Forever
        { "Slavecrusher Grox", npc = 258966, level = 42,
            274996, -- Resistance Breaker Spaulder
            274997, -- Chain of Binding
            274995, -- Slavecrusher Scepter
            273101, -- Blueprint: Expert Campfire
        },
        { "Twilight Commander Zarmok", npc = 258972, level = 43,
            275000, -- Zarmok's Plated Signet
            274998, -- Shadowlight Athame
            274999, -- Shadecaster's Leggings
        },
        { "War Handler Ashka", npc = 259281, level = 43,
            275001, -- Bloodied Gutslicer
            275002, -- War Handler's Gaze
            275003, -- Worgbinder's Treads
        },
        { "Nar'gurk", npc = 258964, level = 44,
            275004, -- Chain of the Corruptor
            275005, -- Krol'dok Warplate Chest
            275006, -- Krol'dok Warplate Helmet
        },
        { "Bossman Toof", npc = 264773, level = 42,
            286430, -- Toofbreaker
            286429, -- Big-Belly Belt
            286428, -- Band of Bossman
        },
        { "Kroog", npc = 262716, level = 41, rare = true,
            279863, -- Black Horn Necklace
            279857, -- Kroog's Backscratcher
        },
        { "Overlord Mugg", npc = 258968, level = 45,
            275009, -- Emblem of Slamming
            275007, -- Mugg's Jabber
            275008, -- Mugg's Crosser
            275010, -- Strongly Scented Hood
        },
    },
    ["alcaz prison"] = { -- WoW Forever
        { "Overseer Wrex", npc = 255391, level = 50,
            276733, -- Grips of Control
            276734, -- Wrex's Pinky Ring
            276732, -- Alcaz Willcrusher
        },
        { "The Questioner", npc = 256236, level = 51,
            276742, -- Girdle of Extracted Answers
            276743, -- Fingerbreaker Stamp
            276741, -- Defias Enforcer's Shoulderpads
            274029, -- Ornate Shackle Key
        },
        { "Tidemistress Ca'zass", npc = 255997, level = 50,
            276735, -- Tidesong Wand
            276736, -- Seascale Bracers
            276737, -- Cloak of the Tidemistress
            273883, -- Ca'zass's Head
        },
        { "Katerina the Cleaner", npc = 257016, level = 52,
            276739, -- Cutthroat Chestguard
            276738, -- Katerina's Shanker
            276740, -- Sentimental Locket
        },
        { "Blazeroar", npc = 255702, level = 53,
            276744, -- Zarla's Snack Pouch
            276745, -- Beastbond Robe
            276746, -- Defias Enforcer's Legguards
            276890, -- Zarla's Journal
        },
    },
    ["blackmaw hold"] = { -- WoW Forever
        { "Impaan the Imprisoner", npc = 247206, level = 57,
            280057, -- Robes of Dark Summons
            280056, -- Flameslash Crescent
            280058, -- Impish Chain Hood
        },
        { "Bonesnout the Unbroken", npc = 247198, level = 58,
            280059, -- Tuskblade Halberd
            280060, -- Lucky Shovelnose Tuft
            280061, -- Spike Crested Bracers
        },
        { "Moontouched Wanderer", npc = 269104, level = 55, rare = true,
            280080, -- Claymore of Two Moons
            280079, -- Lunarlight Robe
        },
        { "Gortek the Apprentice", npc = 269111, level = 55, rare = true,
            280077, -- Fist of Revelation
            280078, -- Apprentice's Protective Treads
        },
        { "Tunnelweb Matriarch", npc = 250034, level = 55, rare = true,
            280085, -- Tunnelweb Pincer
            280086, -- Octofinger Gauntlets
        },
        { "Sabella No-Eyes", npc = 269151, level = 55, rare = true,
            280083, -- Truesight Rifle
            280084, -- Furbolg Rib Protector
        },
        { "Mopes", npc = 247412, level = 55, rare = true,
            280082, -- Staff of Sorrow
            280081, -- Sad-Sack Sandals
        },
        { "Withermaw", npc = 247195, level = 58,
            280063, -- Bloodfur Bulwark
            280062, -- Cloak of the Fleshborer
            280064, -- Withering Grips
        },
        { "Elder Shaman Bloodmane", npc = 247209, level = 59,
            280070, -- Veilpiercer Girdle
            280069, -- Shamanic Wristguards
            280068, -- Bloody Claws of Attack
        },
        { "Blackmaw Behemoth", npc = 247207, level = 59,
            280065, -- Behemoth Bones
            280066, -- Trousers of the Ebon Giant
            280067, -- Blackmaw Chain Belt
        },
        { "Unbound Spirit", npc = 247231, level = 59,
            280072, -- Cowl of Dark Ambition
            280073, -- Burnished Pridescales
            280071, -- Flamebreak Talisman
        },
        { "Varrox Bleakhoof", npc = 247234, level = 60,
            280076, -- Horns of Varrox
            280075, -- Bleak Eye Shoulderplates
            280074, -- Scalding Flamehoof
        },
    },
    ["shapers terrace"] = { -- WoW Forever
        { "Titanosaur", npc = 253201, level = 61,
            280009, -- Titanosaur Scale Pendant
            280011, -- Deeproar Cord
            280010, -- Gargantuan Wristguards
        },
        { "Venomridge", npc = 261813, level = 61,
            280015, -- Venomvessel Ring
            280017, -- Octoclaw Chain Boots
            280016, -- Spiderchitin Wrap
        },
        { "Thunderhoof", npc = 261812, level = 61,
            280018, -- Hammer of Thundering Hooves
            280020, -- Deep Jungle Rifle
            280019, -- Dinofrill Casque
        },
        { "Direhorn Matriarch", npc = 262127, level = 61,
            280045, -- Regal Direhorn Drape
            280022, -- Scaleguard Scimitar
            280021, -- Tooth of the Matriarch
        },
        { "Cinder", npc = 261974, level = 61,
            280029, -- Cinderedge Crescent
            280028, -- Heartflame Gauntlets
        },
        { "Bolt", npc = 262081, level = 62,
            280031, -- Sparklance Wand
            280032, -- Bolt's Charged Eyeball
        },
        { "Snowtalon", npc = 262297, level = 62,
            280026, -- Albinofur Grips
            280027, -- Crownroar Chestplate
        },
        { "Vitrix", npc = 272561, level = 62,
            280032, -- Bolt's Charged Eyeball
            280026, -- Albinofur Grips
            280031, -- Sparklance Wand
            280029, -- Cinderedge Crescent
            280027, -- Crownroar Chestplate
            280028, -- Heartflame Gauntlets
        },
        { "Izha'Rel and Tor'Rel", npc = 253218, level = 61,
            280014, -- Raptorscale Bulwark
            280013, -- Frostfang Mail Vest
            280012, -- Talon of Tor'Rel
        },
        { "Nanaya", npc = 261809, level = 62,
            280023, -- Nanaya's Control Spire
            280025, -- Leggings of Curation
            273128, -- Maker's Spark
            280024, -- Legplates of Reinforced Crystal
            273116, -- Blueprint: Arcane Forge
        },
        { "King Op", npc = 261993, rare = true,
            280027, -- Crownroar Chestplate
            280026, -- Albinofur Grips
        },
    },
}

-- Lookups by boss name and NPC ID, and the dungeon of each boss name, built on first use (not while the addon loads).
local BY_BOSS, BY_NPC, KEY_OF_BOSS
local function Index()
    if not BY_BOSS then
        BY_BOSS, BY_NPC, KEY_OF_BOSS = {}, {}, {}
        for key, bosses in pairs(LOOT) do
            for _, boss in ipairs(bosses) do
                local name = Simple(boss[1]) or boss[1]
                BY_BOSS[name] = boss
                BY_NPC[boss.npc] = boss
                KEY_OF_BOSS[name] = key
            end
        end
    end
    return BY_BOSS, BY_NPC, KEY_OF_BOSS
end

-- The dungeons in level order: key, English name, and the level range the group finder suggests for it (the
-- Classic ranges; a dungeon outside your range is shown faded in the loot book).
local DUNGEONS = {
    { "ragefire chasm", "Ragefire Chasm", 13, 18 }, { "wailing caverns", "Wailing Caverns", 17, 24 },
    { "deadmines", "The Deadmines", 17, 26 }, { "shadowfang keep", "Shadowfang Keep", 22, 30 },
    { "stockade", "The Stockade", 24, 32 }, { "blackfathom deeps", "Blackfathom Deeps", 24, 32 },
    { "gnomeregan", "Gnomeregan", 29, 38 }, { "razorfen kraul", "Razorfen Kraul", 29, 38 },
    { "scarlet monastery graveyard", "Scarlet Monastery - Graveyard", 26, 36 },
    { "scarlet monastery library", "Scarlet Monastery - Library", 29, 39 },
    { "scarlet monastery armory", "Scarlet Monastery - Armory", 32, 42 },
    { "scarlet monastery cathedral", "Scarlet Monastery - Cathedral", 35, 45 },
    { "razorfen downs", "Razorfen Downs", 37, 46 },
    { "uldaman", "Uldaman", 41, 51 }, { "zulfarrak", "Zul'Farrak", 44, 54 }, { "maraudon", "Maraudon", 46, 55 },
    { "sunken temple", "Sunken Temple", 50, 56 }, { "blackrock depths", "Blackrock Depths", 52, 60 },
    { "lower blackrock spire", "Lower Blackrock Spire", 55, 60 },
    { "upper blackrock spire", "Upper Blackrock Spire", 58, 60 },
    { "dire maul east", "Dire Maul - East", 55, 60 },
    { "dire maul west", "Dire Maul - West", 57, 60 }, { "dire maul north", "Dire Maul - North", 57, 60 },
    { "scholomance", "Scholomance", 58, 60 }, { "stratholme main gate", "Stratholme - Main Gate", 58, 60 },
    { "stratholme service entrance", "Stratholme - Service Entrance", 58, 60 },
    -- WoW Forever dungeons (their ranges as the game lists them)
    { "hall of thanes", "Hall of Thanes", 13, 20 }, { "ruins of lordaeron", "Ruins of Lordaeron", 15, 22 },
    { "excavation site wetlands", "Excavation Site: Wetlands", 26, 33 },
    { "city of dalaran", "City of Dalaran", 28, 35 }, { "drowned city", "The Drowned City", 35, 42 },
    { "kroldok stronghold", "Krol'dok Stronghold", 40, 47 }, { "alcaz prison", "Alcaz Prison", 48, 55 },
    { "blackmaw hold", "Blackmaw Hold", 55, 60 }, { "shapers terrace", "Shaper's Terrace", 58, 60 },
}

-- Dungeons whose wings are separate runs under one game name: the names a wing goes by (group finder, journal and
-- the common short ones), the map IDs of its floors and the fight IDs of its last boss: the game's dungeon name alone
-- does not tell the wing, the map the player stands on does.
local WINGS = {
    ["scarlet monastery graveyard"] = { family = "scarlet monastery", maps = { 302 }, encounters = { 444, 445 },
        "scarlet monastery graveyard" },
    ["scarlet monastery library"] = { family = "scarlet monastery", maps = { 303 }, encounters = { 446, 447 },
        "scarlet monastery library" },
    ["scarlet monastery armory"] = { family = "scarlet monastery", maps = { 304 }, encounters = { 448 },
        "scarlet monastery armory" },
    ["scarlet monastery cathedral"] = { family = "scarlet monastery", maps = { 305 }, encounters = { 449, 450 },
        "scarlet monastery cathedral" },
    -- (the two halves of the spire share floors of the map: the bosses alone tell them apart)
    ["lower blackrock spire"] = { family = "blackrock spire", maps = {}, encounters = { 275 },
        "lower blackrock spire" },
    ["upper blackrock spire"] = { family = "blackrock spire", maps = {}, encounters = { 280, 3069 },
        "upper blackrock spire" },
    ["dire maul east"] = { family = "dire maul", maps = { 239, 240 }, encounters = { 346 },
        "dire maul east", "dire maul warpwood quarter" },
    ["dire maul west"] = { family = "dire maul", maps = { 236, 237, 238 }, encounters = { 361 },
        "dire maul west", "dire maul capital gardens" },
    ["dire maul north"] = { family = "dire maul", maps = { 235 }, encounters = { 368 },
        "dire maul north", "dire maul gordok commons" },
    ["stratholme main gate"] = { family = "stratholme", maps = { 317 }, encounters = { 478 },
        "stratholme main gate", "stratholme living", "stratholme live" },
    ["stratholme service entrance"] = { family = "stratholme", maps = { 318 }, encounters = { 484 },
        "stratholme service entrance", "stratholme service gate", "stratholme undead", "stratholme dead" },
}

-- The table's key of a dungeon name (a wing such as "Scarlet Monastery: Library" gives the whole dungeon), or nil.
local function FindKey(instanceName)
    local name = Simple(instanceName)
    name = name and name:gsub("^the ", "")
    if not name then
        return nil
    end
    if LOOT[name] then
        return name
    end
    for key, wing in pairs(WINGS) do
        for _, alias in ipairs(wing) do
            if name:find(alias, 1, true) == 1 then
                return key
            end
        end
    end
    for dungeon in pairs(LOOT) do
        if name:find(dungeon, 1, true) == 1 then
            return dungeon
        end
    end
    return nil
end

-- The loot book asks for the key of every saved run on each redraw, and the names never change: answers are kept
-- (a few dozen dungeon names at most). Secret values are never used as a key.
local keyOfName = {} -- [instance name] = key, or false
local function KeyOf(instanceName)
    if not PlainString(instanceName) then
        return FindKey(instanceName)
    end
    local key = keyOfName[instanceName]
    if key == nil then
        key = FindKey(instanceName) or false
        keyOfName[instanceName] = key
    end
    return key or nil
end

-- The wing whose list `field` (maps / encounters) holds this ID, or nil.
local function WingOf(field, id)
    for key, wing in pairs(WINGS) do
        for _, v in ipairs(wing[field]) do
            if v == id then
                return key
            end
        end
    end
    return nil
end

local function WingOfFight(encounterID)
    return WingOf("encounters", encounterID)
end

-- The wing of a map ID (the map the player stands on), or nil.
local function WingOfMap(mapID)
    return type(mapID) == "number" and WingOf("maps", mapID) or nil
end

-- The table's key of a boss you killed: by its fight ID (any client language), else by its English name.
local function KeyOfBoss(encounterID, name)
    local key = encounterID and (WingOfFight(encounterID) or KeyOf(ns.DungeonBook.InstanceOf(encounterID)))
    local _, _, keyOfBoss = Index()
    return key or keyOfBoss[Simple(name) or ""]
end

-- The table's key of a saved run's dungeon: by its name, else by its kills and drops. The game calls every wing of
-- Dire Maul (and Stratholme) by one name, so there the bosses tell which wing it was.
local function KeyOfRun(run)
    if run.wing and WINGS[run.wing] then
        return run.wing -- seen on the map inside
    end
    local key = KeyOf(run.name)
    for _, k in ipairs(not key and run.kills or {}) do
        key = KeyOfBoss(k.id, k.name)
        if key then
            return key
        end
    end
    for _, d in ipairs(not key and run.drops or {}) do
        key = KeyOfBoss(nil, d.boss)
        if key then
            return key
        end
    end
    return key
end

-- True when the key is a wing that the loot book lists as a dungeon of its own.
local function IsWing(key)
    return key ~= nil and WINGS[key] ~= nil
end

-- The key shared by all wings of the key's dungeon (the key itself for a dungeon without such wings).
local function Family(key)
    return key and WINGS[key] and WINGS[key].family or key
end

-- The key shared by the wings of a dungeon whose name starts with that dungeon's name ("Dire Maul - Gordok Commons",
-- or just "Dire Maul"), or nil: pictures the game lists under any of its names then fit every wing.
local function FamilyOf(instanceName)
    local name = Simple(instanceName)
    name = name and name:gsub("^the ", "")
    for _, wing in pairs(name and WINGS or {}) do
        if name:find(wing.family, 1, true) == 1 then
            return wing.family
        end
    end
    return nil
end

-- The English name of a dungeon the table knows, or nil.
local function NameOf(key)
    for _, d in ipairs(DUNGEONS) do
        if d[1] == key then
            return d[2]
        end
    end
    return nil
end

-- The suggested level range of a dungeon the table knows (min, max), or nil.
local function LevelRange(key)
    for _, d in ipairs(DUNGEONS) do
        if d[1] == key then
            return d[3], d[4]
        end
    end
    return nil
end

-- The bosses of a dungeon, { { boss name, npc = NPC ID, itemID, ... }, ... }, or nil. The name of a dungeon split into
-- wings gives the bosses of all of them, in the table's order.
local wholeOf = {} -- [family] = bosses of all its wings
local function Dungeon(instanceName)
    local key = KeyOf(instanceName)
    if key then
        return LOOT[key]
    end
    local family = FamilyOf(instanceName)
    if family and not wholeOf[family] then
        local all = {}
        for _, d in ipairs(DUNGEONS) do
            if Family(d[1]) == family then
                for _, boss in ipairs(LOOT[d[1]]) do
                    all[#all + 1] = boss
                end
            end
        end
        wholeOf[family] = all
    end
    return family and wholeOf[family]
end

-- { { key = , name = English name }, ... } of every dungeon the table knows, in level order.
local function List()
    local list = {}
    for _, d in ipairs(DUNGEONS) do
        if LOOT[d[1]] and #LOOT[d[1]] > 0 then
            list[#list + 1] = { key = d[1], name = d[2] }
        end
    end
    return list
end

-- The NPC IDs of the bosses whose look the table does not have (their faces are learned in the game).
local function MissingLooks()
    local list = {}
    for _, bosses in pairs(LOOT) do
        for _, boss in ipairs(bosses) do
            if not boss.look then
                list[#list + 1] = boss.npc
            end
        end
    end
    return list
end

-- The item IDs a boss can drop, found by its name or NPC ID; nil for a boss the table does not know.
local function Boss(name, npcID)
    local byBoss, byNpc = Index()
    local boss = (npcID and byNpc[npcID]) or byBoss[Simple(name) or ""]
    if not boss then
        return nil
    end
    local items = {}
    for i = 2, #boss do
        items[#items + 1] = boss[i]
    end
    return items
end

local function CanDrop(bossName, itemID)
    local boss = Index()[Simple(bossName) or ""]
    if not boss or type(itemID) ~= "number" then
        return false
    end
    for i = 2, #boss do
        if boss[i] == itemID then
            return true
        end
    end
    return false
end

-- Full dungeon loot info (key, English name, level range, bosses with npc & itemIDs), or nil.
local function DungeonInfo(instanceName)
    local key = KeyOf(instanceName)
    local list = Dungeon(instanceName)
    if not list then
        return nil
    end
    local minL, maxL = LevelRange(key)
    if not key then -- every wing: from the lowest to the highest
        key = FamilyOf(instanceName)
        for _, d in ipairs(DUNGEONS) do
            if Family(d[1]) == key then
                minL, maxL = math.min(minL or d[3], d[3]), math.max(maxL or d[4], d[4])
            end
        end
    end
    local bosses = {}
    for _, b in ipairs(list) do
        local items = {}
        for i = 2, #b do
            items[#items + 1] = b[i]
        end
        bosses[#bosses + 1] = { name = b[1], npc = b.npc, look = b.look, level = b.level, rare = b.rare, items = items }
    end
    return { key = key, name = NameOf(key) or instanceName, minLevel = minL, maxLevel = maxL, bosses = bosses }
end

local function IsBossNPC(npcID)
    if type(npcID) ~= "number" then
        return false
    end
    local _, byNpc = Index()
    return byNpc[npcID] ~= nil
end

-- ===== shared with the other files =====
ns.LootTable = { Dungeon = Dungeon, DungeonInfo = DungeonInfo, IsBossNPC = IsBossNPC, KeyOf = KeyOf, KeyOfRun = KeyOfRun,
    List = List, LevelRange = LevelRange, IsWing = IsWing, Family = Family, FamilyOf = FamilyOf, NameOf = NameOf,
    WingOfMap = WingOfMap, KeyOfBoss = KeyOfBoss, MissingLooks = MissingLooks, Boss = Boss, CanDrop = CanDrop }
