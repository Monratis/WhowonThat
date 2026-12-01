-- Luacheck configuration for WoW Forever (Midnight engine, Lua 5.4)
std = "lua54"
max_line_length = false
unused = false
allow_defined_top = true
exclude_files = { "src/libs" } -- third-party libraries are used as they are

-- Ignore certain warnings common in WoW addons
ignore = {
    "212", -- Unused argument (common in WoW event handlers)
    "11", -- undefined / non-standard globals: the WoW API has thousands of globals, not all listed here
    "14", -- undefined fields of globals (Settings.*, C_LootHistory.* ...)
    "4", -- shadowing
    "6", -- whitespace
    "131", -- unused global: slash command globals (SLASH_*) are read by the game, not by the addon
}

-- WoW Engine and Addon globals
globals = {
    -- WoW Engine & UI
    "GetInventoryItemLink",
    "GetDetailedItemLevelInfo",
    "CreateFrame",
    "PixelUtil",
    "DEFAULT_CHAT_FRAME",
    "NUM_CHAT_WINDOWS",
    "ChatTypeInfo",
    "Settings",
    "AddonCompartmentFrame",
    "EventRegistry",
    "HideUIPanel",
    "SlashCmdList",
    "SLASH_WHOWONTHAT1",
    "SLASH_WHOWONTHAT2",
    "UnitName",
    "GetRealmName",
    "GetNormalizedRealmName",
    "GetItemInfo",
    "wipe",
    "date",
    "time",
    "issecretvalue",

    -- Modern WoW APIs
    "C_LootHistory",
    "C_SpecializationInfo",
    "C_Traits",
    "C_ClassTalents",
    "GetLootRollItemInfo",
    "GetLootRollItemLink",
    "GetLootRollTimeLeft",
    "RollOnLoot",
    "ConfirmLootRoll",
    "StaticPopup_Hide",
    "GameEvent",
    "C_Timer",
    "Minimap",
    "GetMinimapShape",
    "GetCursorPosition",
    "GetLFGDungeonInfo",
    "EJ_GetInstanceInfo",
    "EJ_GetNumTiers",
    "EJ_SelectTier",
    "EJ_GetCurrentTier",
    "EJ_GetInstanceByIndex",
    "EJ_SelectInstance",
    "EJ_GetEncounterInfoByIndex",
    "EJ_GetCreatureInfo",
    "EncounterJournal",
    "SetPortraitTextureFromCreatureDisplayID",
    "GetLocale",
    "UISpecialFrames",
    "UnitClass",
    "UnitLevel",
    "IsAltKeyDown",
    "PlaySound",
    "SOUNDKIT",
    "RaidNotice_AddMessage",
    "RaidWarningFrame",

    -- SavedVariables
    "WhoWonThatDB",
    "WhoWonThatCharDB",
    "QuestTrackerProAPI",
    "WhoWonThatAPI",

    -- Global table
    "_G",
}
