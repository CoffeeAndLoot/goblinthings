std = "lua51"
max_line_length = 120
self = false
globals = {
    "GoblinThingsDB", "SLASH_GOBLINTHINGS1", "SLASH_GOBLINTHINGS2", "SLASH_GOBLINFLYOUT1", "SLASH_GOBLINFLYOUT2",
    "SlashCmdList",
    "QuestObjectiveTracker",  -- API.SetTrackerSort sets its BuildQuestWatchInfos
}
read_globals = {
    "print", "CreateFrame", "UIParent", "UISpecialFrames", "GameTooltip",
    "Settings", "SettingsPanel", "HideUIPanel",
    "Minimap", "GetCursorPosition", "GetPhysicalScreenSize", "C_Timer",
    "IsShiftKeyDown", "C_GossipInfo", "C_QuestLog",
    "GetNumActiveQuests", "GetActiveTitle", "GetActiveQuestID",
    "GetNumAvailableQuests", "GetAvailableQuestInfo", "GetAvailableTitle",
    "GetQuestID", "QuestFlagsPVP", "QuestGetAutoAccept", "GetSuggestedGroupSize", "GetTitleText",
    "IsQuestCompletable", "GetQuestMoneyToGet", "GetNumQuestChoices",
    "SelectActiveQuest", "SelectAvailableQuest", "AcceptQuest", "AcknowledgeAutoAcceptQuest",
    "CompleteQuest", "GetQuestReward",
    "C_Container", "C_Item", "CanMerchantRepair", "GetRepairAllCost", "GetMoney", "RepairAllItems",
    "C_CVar", "ConsoleGetAllCommands", "CancelDuel", "DeclineGuild",
    "StopCinematic", "MovieFrame", "GetCurrentCinematicSummary", "UnitRace", "C_Map", "C_Spell", "C_Texture",
    "QuestObjectiveTrackerMixin",
    "AcceptGroup", "IsGuildMember", "C_FriendList", "C_BattleNet", "WillAcceptInviteRemoveQueues", "StaticPopup_FindVisible",
    "StaticPopup_Hide", "C_SummonInfo", "Enum", "UnitAffectingCombat", "PlayerCanTeleport",
    "GetNumLootItems", "GetLootSlotInfo", "LootSlot", "UnitLevel",
    "UnitXP", "UnitXPMax", "IsXPUserDisabled", "GameRulesUtil", "issecretvalue",
    "WorldMapFrame", "C_NamePlate", "C_TooltipInfo",
    "C_Trainer", "GetNumTrainerServices", "GetTrainerServiceInfo", "GetTrainerServiceCost", "BuyTrainerService",
    "InCombatLockdown", "GetProfessions", "GetProfessionInfo", "C_SpellBook", "C_TradeSkillUI", "ActionButtonUtil", "GetActionInfo", "GetNumMacros", "GetMacroInfo", "Constants", "CreateMacro", "PickupMacro", "EditMacro", "ShowMacroFrame", "MacroFrame", "MacroEditButton_OnClick", "MacroEditButton", "SecureHandlerExecute", "C_AddOns", "SecureHandlerWrapScript",
    "C_Bank", "TooltipDataProcessor", "ItemRefTooltip", "GetRealmName", "UnitName",
}
