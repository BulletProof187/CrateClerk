-- CrateClerk supply lists. Bundle sizes and rewards follow the Forever supply turn-ins.
local ADDON, ns = ...

ns.FAVOR_CURRENCY = 3402
ns.SEALED_WRIT = 248206 -- legacy generic sealed writ (AH / footer price)
-- Ranked sealed writs (Special Deliveries reward choices; You're Hired! grants Journeyman).
ns.SEALED_WRIT_BY_RANK = {
    Journeyman = { id = 262888, label = "Sealed Journeyman's Writ" },
    Expert = { id = 262889, label = "Sealed Expert's Writ" },
    Artisan = { id = 262890, label = "Sealed Artisan's Writ" },
}

local function PlainTipName(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    name = name:gsub("^%s*%[", ""):gsub("%]%s*$", "")
    -- Curly apostrophe and acute accent, as item names sometimes use either.
    name = name:gsub("\226\128\153", "'"):gsub("\194\180", "'")
    return name
end

ns.sealedWritIDByName = {}
for _, info in pairs(ns.SEALED_WRIT_BY_RANK) do
    if type(info) == "table" and info.id and info.label then
        ns.sealedWritIDByName[info.label] = info.id
        local plain = PlainTipName(info.label)
        if plain then ns.sealedWritIDByName[plain] = info.id end
    end
end

function ns.SealedWritIDByName(name)
    local plain = PlainTipName(name)
    if not plain then return nil end
    return ns.sealedWritIDByName[plain]
end
ns.RECEIPT_ITEM = 262902
ns.RECEIPT_LABEL = "Forged Delivery Receipt"
ns.RECEIPT_FAVOR = 15
ns.RECEIPT_REP = 50
ns.RECEIPT_COIN = 100
-- Stamp receipt (Forged Delivery Receipt) on an empty Waylaid Crate → this item; hand in via Crate Return.
ns.NOTARIZED_ITEM = 262917
ns.CRATE_RETURN_QUEST = 93862
ns.WRIT_SCAN_MIN, ns.WRIT_SCAN_MAX = 264000, 264200
-- Background writ questID learning range at login (not a user slash command).
ns.QUEST_SCAN_MIN, ns.QUEST_SCAN_MAX = 94200, 94370

ns.RANK = {
    Apprentice = { level = 10, order = 1 },
    Journeyman = { level = 10, order = 2 },
    Expert = { level = 20, order = 3 },
    Artisan = { level = 35, order = 4 },
}
ns.WRIT_RANK = { Journeyman = 1, Expert = 2, Artisan = 3 }
-- Forever Dec 8 2026 hotfix: one-time writs. Rep is the published amount.
-- WRIT_COIN is the typical pouch (copper), not the "up to" cap (1g / 2g50s / 6g).
-- Sample means scaled by the Dec 8 cap ratios: 67s20c, 1g95s90c, 4g41s75c.
-- Sheets, tips, and Plan take it through ns.WritCoin, then ScoreWrit's row.coin.
ns.WRIT_REP = { Journeyman = 175, Expert = 225, Artisan = 300 }
ns.WRIT_COIN = { Journeyman = 6720, Expert = 19590, Artisan = 44175 }

function ns.WritCoin(rank)
    local coin = rank and ns.WRIT_COIN[rank]
    return coin or 0
end
-- One-time intro quests from Dokimi / Marcy Baker — never learn or track as writs.
-- Quest IDs: AHledger Forever player recordings (Alliance Marcy / Horde Dokimi).
ns.IGNORE_QUEST_TITLES = {
    ["you're hired!"] = true,
    ["special deliveries"] = true,
}
ns.YOURE_HIRED = {
    title = "You're Hired!",
    Alliance = 100360,
    Horde = 100361,
    rep = 3000, -- base; display via ns.RepOf (Diplomat)
}
ns.SPECIAL_DELIVERIES = {
    title = "Special Deliveries",
    Alliance = 100362,
    Horde = 100363,
    rep = 4000, -- base; display via ns.RepOf (Diplomat)
    -- Reward choice ranks (same sealed writs for both factions).
    sealedRanks = { "Journeyman", "Expert", "Artisan" },
}

-- favor and coin (copper) paid at the crate NPC. kind is "plain" or "made".
ns.PAYOUT = {
    Apprentice = { plain = { favor = 5, coin = 250 }, made = { favor = 10, coin = 500 } },
    Journeyman = { plain = { favor = 10, coin = 500 }, made = { favor = 20, coin = 1000 } },
    Expert = { plain = { favor = 15, coin = 750 }, made = { favor = 30, coin = 1500 } },
    Artisan = { plain = { favor = 20, coin = 1000 }, made = { favor = 40, coin = 2000 } },
}

ns.SUPPLY_FACTION = { Alliance = 2586, Horde = 2587 }
ns.FRIENDLY = 5
ns.VENDORS = {
    Alliance = { crates = "Marcy Baker (Redridge)", scribe = "Dianne Softstep" },
    Horde = { crates = "Dokimi (Crossroads)", scribe = "Kurvelk Shadowhoof" },
}
ns.CRATES = {
    
    { id = 248684, name = "Apprentice Textiles", tier = "Apprentice", kind = "plain", bundles = {
        { id = 2589, count = 40, label = "Linen Cloth" }, { id = 2318, count = 20, label = "Light Leather" } } },
    { id = 248683, name = "Apprentice Ore", tier = "Apprentice", kind = "plain", bundles = {
        { id = 2770, count = 20, label = "Copper Ore" }, { id = 2771, count = 20, label = "Tin Ore" } } },
    { id = 248682, name = "Apprentice Herbs", tier = "Apprentice", kind = "plain", bundles = {
        { id = 2447, count = 20, label = "Peacebloom" }, { id = 765, count = 20, label = "Silverleaf" }, { id = 2449, count = 10, label = "Earthroot" },
        { id = 785, count = 10, label = "Mageroyal" }, { id = 2450, count = 10, label = "Briarthorn" } } },
    { id = 248685, name = "Apprentice Curiosities", tier = "Apprentice", kind = "plain", bundles = {
        { id = 10940, count = 20, label = "Strange Dust" }, { id = 10939, count = 4, label = "Greater Magic Essence" },
        { id = 10978, count = 6, label = "Small Glimmering Shard" }, { id = 11084, count = 2, label = "Large Glimmering Shard" } } },
    { id = 248702, name = "Apprentice Fabrics", tier = "Apprentice", kind = "made", bundles = {
        { id = 4231, count = 2, label = "Cured Light Hide" }, { id = 2996, count = 20, label = "Bolt of Linen Cloth" } } },
    { id = 248703, name = "Apprentice Ingots", tier = "Apprentice", kind = "made", bundles = {
        { id = 2840, count = 20, label = "Copper Bar" }, { id = 3576, count = 20, label = "Tin Bar" }, { id = 2841, count = 10, label = "Bronze Bar" } } },
    { id = 248704, name = "Apprentice Parts", tier = "Apprentice", kind = "made", bundles = {
        { id = 4359, count = 16, label = "Handful of Copper Bolts" }, { id = 4361, count = 16, label = "Copper Tube" }, { id = 4363, count = 4, label = "Copper Modulator" } } },

    
    { id = 248688, name = "Journeyman Textiles", tier = "Journeyman", kind = "plain", bundles = {
        { id = 2592, count = 40, label = "Wool Cloth" }, 
        { id = 4306, count = 40, label = "Silk Cloth" }, { id = 2319, count = 20, label = "Medium Leather" } } },
    { id = 248687, name = "Journeyman Ore", tier = "Journeyman", kind = "plain", bundles = {
        { id = 2775, count = 10, label = "Silver Ore" }, { id = 2772, count = 20, label = "Iron Ore" } } },
    { id = 248686, name = "Journeyman Herbs", tier = "Journeyman", kind = "plain", bundles = {
        { id = 3820, count = 10, label = "Stranglekelp" }, { id = 2453, count = 10, label = "Bruiseweed" }, { id = 3355, count = 10, label = "Wild Steelbloom" },
        { id = 3369, count = 10, label = "Grave Moss" }, { id = 3356, count = 10, label = "Kingsblood" } } },
    { id = 248689, name = "Journeyman Curiosities", tier = "Journeyman", kind = "plain", bundles = {
        { id = 11083, count = 20, label = "Soul Dust" }, { id = 11082, count = 4, label = "Greater Astral Essence" },
        { id = 11138, count = 6, label = "Small Glowing Shard" }, { id = 11139, count = 2, label = "Large Glowing Shard" } } },
    { id = 248705, name = "Journeyman Fabrics", tier = "Journeyman", kind = "made", bundles = {
        { id = 2997, count = 6, label = "Bolt of Woolen Cloth" }, { id = 4305, count = 10, label = "Bolt of Silk Cloth" }, { id = 4233, count = 2, label = "Cured Medium Hide" } } },
    { id = 248706, name = "Journeyman Ingots", tier = "Journeyman", kind = "made", bundles = {
        { id = 2842, count = 10, label = "Silver Bar" }, { id = 3575, count = 20, label = "Iron Bar" } } },
    { id = 248707, name = "Journeyman Parts", tier = "Journeyman", kind = "made", bundles = {
        { id = 4371, count = 8, label = "Bronze Tube" }, { id = 4375, count = 7, label = "Whirring Bronze Gizmo" },
        { id = 4382, count = 4, label = "Bronze Framework" }, { id = 10558, count = 45, label = "Gold Power Core" } } },

    
    { id = 248693, name = "Expert Textiles", tier = "Expert", kind = "plain", bundles = {
        { id = 4338, count = 40, label = "Mageweave Cloth" }, { id = 4234, count = 20, label = "Heavy Leather" } } },
    { id = 248692, name = "Expert Ore", tier = "Expert", kind = "plain", bundles = {
        { id = 2776, count = 10, label = "Gold Ore" }, { id = 3858, count = 20, label = "Mithril Ore" } } },
    { id = 248690, name = "Earthly Expert Herbs", tier = "Expert", kind = "plain", bundles = {
        { id = 3357, count = 20, label = "Liferoot" }, { id = 3818, count = 10, label = "Fadeleaf" }, { id = 3821, count = 10, label = "Goldthorn" }, { id = 3358, count = 10, label = "Khadgar's Whisker" } } },
    { id = 248691, name = "Flowering Expert Herbs", tier = "Expert", kind = "plain", bundles = {
        { id = 3819, count = 10, label = "Wintersbite" }, { id = 4625, count = 10, label = "Firebloom" }, { id = 8831, count = 20, label = "Purple Lotus" }, { id = 8836, count = 10, label = "Arthas' Tears" } } },
    { id = 248694, name = "Expert Curiosities", tier = "Expert", kind = "plain", bundles = {
        { id = 11137, count = 20, label = "Vision Dust" }, { id = 11135, count = 4, label = "Greater Mystic Essence" },
        { id = 11177, count = 6, label = "Small Radiant Shard" }, { id = 11178, count = 2, label = "Large Radiant Shard" } } },
    { id = 248708, name = "Expert Fabrics", tier = "Expert", kind = "made", bundles = {
        { id = 4339, count = 8, label = "Bolt of Mageweave" }, { id = 4236, count = 2, label = "Cured Heavy Hide" } } },
    { id = 248709, name = "Expert Ingots", tier = "Expert", kind = "made", bundles = {
        { id = 3860, count = 20, label = "Mithril Bar" }, { id = 3859, count = 15, label = "Steel Bar" }, { id = 3577, count = 10, label = "Gold Bar" } } },
    { id = 248710, name = "Expert Parts", tier = "Expert", kind = "made", bundles = {
        { id = 4387, count = 8, label = "Iron Strut" }, { id = 10559, count = 5, label = "Mithril Tube" }, { id = 10560, count = 12, label = "Unstable Trigger" }, { id = 10561, count = 5, label = "Mithril Casing" } } },

    
    { id = 248698, name = "Artisan Textiles", tier = "Artisan", kind = "plain", bundles = {
        { id = 14047, count = 40, label = "Runecloth" }, { id = 4304, count = 20, label = "Thick Leather" }, { id = 8170, count = 20, label = "Rugged Leather" } } },
    { id = 248697, name = "Artisan Ore", tier = "Artisan", kind = "plain", bundles = {
        { id = 7911, count = 10, label = "Truesilver Ore" }, { id = 10620, count = 20, label = "Thorium Ore" }, { id = 11099, count = 20, label = "Dark Iron Ore" } } },
    { id = 248695, name = "Earthly Artisan Herbs", tier = "Artisan", kind = "plain", bundles = {
        { id = 13464, count = 10, label = "Golden Sansam" }, { id = 8838, count = 20, label = "Sungrass" }, { id = 8839, count = 10, label = "Blindweed" },
        { id = 8845, count = 10, label = "Ghost Mushroom" }, { id = 8846, count = 10, label = "Gromsblood" } } },
    { id = 248696, name = "Flowering Artisan Herbs", tier = "Artisan", kind = "plain", bundles = {
        { id = 13463, count = 20, label = "Dreamfoil" }, { id = 13465, count = 20, label = "Mountain Silversage" }, { id = 13466, count = 20, label = "Plaguebloom" }, { id = 13467, count = 20, label = "Icecap" } } },
    { id = 248699, name = "Artisan Curiosities", tier = "Artisan", kind = "plain", bundles = {
        { id = 11176, count = 20, label = "Dream Dust" }, { id = 11175, count = 4, label = "Greater Nether Essence" },
        { id = 14343, count = 6, label = "Small Brilliant Shard" }, { id = 14344, count = 2, label = "Large Brilliant Shard" } } },
    { id = 248711, name = "Artisan Fabrics", tier = "Artisan", kind = "made", bundles = {
        { id = 14048, count = 8, label = "Bolt of Runecloth" }, { id = 8172, count = 2, label = "Cured Thick Hide" } } },
    { id = 248712, name = "Artisan Ingots", tier = "Artisan", kind = "made", bundles = {
        { id = 11371, count = 2, label = "Dark Iron Bar" }, { id = 6037, count = 10, label = "Truesilver Bar" }, { id = 12359, count = 20, label = "Thorium Bar" } } },
    { id = 248713, name = "Artisan Parts", tier = "Artisan", kind = "made", bundles = {
        { id = 15994, count = 5, label = "Thorium Widget" }, { id = 18631, count = 5, label = "Truesilver Transformer" }, { id = 16000, count = 2, label = "Thorium Tube" } } },
}


local RAW = {
    Alchemy = {
        Journeyman = {
            { 264012, 3383, 1, "Elixir of Wisdom" },
            { 264019, 5996, 1, "Draught of Water Breathing" },
            { 264013, 3385, 1, "Lesser Mana Potion" },
            { 264017, 3388, 1, "Lesser Troll's Blood Elixir" },
            { 264014, 6048, 1, "Shadow Protection Potion" },
            { 264016, 3390, 1, "Elixir of Lesser Agility" },
            { 264011, 3391, 1, "Elixir of Ogre Strength", "Elixir of Ogre's Strength" },
            { 264015, 5634, 1, "Free Action Potion" },
            { 264018, 8951, 1, "Elixir of Defense" },
        },
        Expert = {
            { 264062, 3827, 1, "Mana Potion" },
            { 264057, 3823, 1, "Lesser Invisibility Potion" },
            { 264064, 3824, 1, "Shadow Oil" },
            { 264061, 5633, 1, "Great Rage Potion" },
            { 264056, 6050, 1, "Frost Protection Potion" },
            { 264066, 8949, 1, "Elixir of Agility" },
            { 264059, 6052, 1, "Nature Protection Potion" },
            { 264063, 6049, 1, "Fire Protection Potion" },
            { 264060, 10592, 1, "Catseye Draught" },
            { 264065, 9061, 1, "Goblin Rocket Fuel" },
            { 264067, 9144, 1, "Wildvine Potion" },
            { 264058, 4623, 1, "Lesser Stoneshield Potion" },
        },
        Artisan = {
            { 264117, 12190, 1, "Dreamless Sleep Potion" },
            { 264120, 9088, 1, "Gift of Arthas" },
            { 264124, 246948, 1, "Distilled Firewater" },
            { 264116, 9224, 1, "Potion of Demon Slaying", "Potion of Demonslaying" },
            { 264119, 9233, 1, "Draught of Detect Demon" },
            { 264122, 3387, 1, "Limited Invulnerability Potion" },
            { 264118, 13457, 1, "Greater Fire Protection Potion" },
            { 264123, 18253, 1, "Major Rejuvenation Potion" },
            { 264121, 13513, 1, "Flask of Chromatic Resistance" },
        },
    },
    Blacksmithing = {
        Journeyman = {
            { 264023, 15869, 1, "Silver Skeleton Key" },
            { 264027, 3848, 1, "Big Bronze Knife" },
            { 264020, 5540, 1, "Pearl-handled Dagger", "Pearl-Handled Dagger" },
            { 264025, 2865, 1, "Rough Bronze Leggings" },
            { 264021, 11128, 1, "Golden Rod" },
            { 264024, 3491, 1, "Heavy Bronze Mace" },
            { 264022, 5541, 1, "Iridescent Hammer" },
            { 264028, 3484, 1, "Green Iron Boots" },
            { 264026, 3485, 1, "Green Iron Gauntlets" },
        },
        Expert = {
            { 264075, 7964, 1, "Solid Sharpening Stone" },
            { 264073, 3853, 1, "Moonsteel Broadsword" },
            { 264077, 11144, 1, "Truesilver Rod" },
            { 264070, 6041, 1, "Steel Weapon Chain" },
            { 264074, 3837, 1, "Golden Scale Coif" },
            { 264069, 9060, 1, "Inlaid Mithril Cylinder" },
            { 264078, 9366, 1, "Golden Scale Gauntlets" },
            { 264068, 7922, 1, "Steel Plate Helm" },
            { 264079, 7941, 1, "Heavy Mithril Axe" },
            { 264071, 7928, 1, "Ornate Mithril Shoulders" },
            { 264072, 7942, 1, "Blue Glittering Axe" },
            { 264076, 7943, 1, "Wicked Mithril Blade" },
        },
        Artisan = {
            { 264127, 7929, 1, "Orcish War Leggings" },
            { 264128, 7969, 1, "Mithril Spurs" },
            { 264132, 15872, 1, "Arcanite Skeleton Key" },
            { 264126, 12416, 1, "Radiant Belt" },
            { 264133, 7947, 1, "Ebon Shiv" },
            { 264131, 12775, 1, "Huge Thorium Battleaxe" },
            { 264125, 12417, 1, "Radiant Circlet" },
            { 264129, 12422, 1, "Imperial Plate Chest" },
            { 264130, 20549, 1, "Darkrune Gauntlets" },
        },
    },
    Engineering = {
        Journeyman = {
            { 264033, 6712, 1, "Practice Lock" },
            { 264037, 8069, 200, "Crafted Solid Shot" },
            { 264036, 4380, 1, "Big Bronze Bomb" },
            { 264034, 4373, 1, "Shadow Goggles" },
            { 264035, 7506, 1, "Gnomish Universal Remote" },
            { 264029, 5507, 1, "Ornate Spyglass" },
            { 264032, 4381, 1, "Minor Recombobulator" },
            { 264031, 4383, 1, "Moonsight Rifle" },
            { 264030, 4384, 1, "Explosive Sheep" },
        },
        Expert = {
            { 264089, 10498, 1, "Gyromatic Micro-Adjustor", "Gyromatic Micro-Adjuster" },
            { 264081, 4392, 1, "Advanced Target Dummy" },
            { 264086, 4852, 1, "Flash Bomb" },
            { 264085, 10560, 1, "Unstable Trigger" },
            { 264090, 11590, 1, "Mechanical Repair Kit" },
            { 264082, 4393, 1, "Craftsman's Monocle" },
            { 264083, 4395, 1, "Goblin Land Mine" },
            { 264088, 10514, 1, "Mithril Frag Bomb" },
            { 264080, 4396, 1, "Mechanical Dragonling" },
            { 264087, 10500, 1, "Fire Goggles" },
            { 264084, 10501, 1, "Catseye Ultra Goggles" },
            { 264091, 16005, 1, "Dark Iron Bomb" },
        },
        Artisan = {
            { 264141, 10548, 1, "Sniper Scope" },
            { 264135, 10504, 1, "Green Lens" },
            { 264140, 18631, 1, "Truesilver Transformer" },
            { 264137, 18645, 1, "Gnomish Alarm-O-Bot" },
            { 264136, 15996, 1, "Lifelike Mechanical Toad" },
            { 264138, 18587, 1, "Goblin Jumper Cables XL" },
            { 264134, 16023, 1, "Masterwork Target Dummy" },
            { 264139, 18232, 1, "Field Repair Bot 74A" },
            { 264142, 21277, 1, "Tranquil Mechanical Yeti" },
        },
    },
    Leatherworking = {
        Journeyman = {
            { 264041, 2317, 1, "Dark Leather Tunic" },
            { 264039, 5958, 1, "Fine Leather Pants" },
            { 264046, 7284, 1, "Red Whelp Gloves" },
            { 264038, 18662, 1, "Heavy Leather Ball" },
            { 264040, 7349, 1, "Herbalist's Gloves" },
            { 264042, 7358, 1, "Pilferer's Gloves" },
            { 264044, 4252, 1, "Dark Leather Shoulders" },
            { 264043, 7371, 1, "Heavy Quiver" },
            { 264045, 4254, 1, "Barbaric Gloves" },
        },
        Expert = {
            { 264093, 5965, 1, "Guardian Cloak" },
            { 264094, 7378, 1, "Dusky Bracers" },
            { 264092, 8174, 1, "Comfortable Leather Hat" },
            { 264098, 7391, 1, "Swift Boots" },
            { 264099, 8192, 1, "Nightscape Shoulders" },
            { 264102, 8189, 1, "Turtle Scale Breastplate" },
            { 264101, 8200, 1, "Big Voodoo Robe" },
            { 264096, 8210, 1, "Wild Leather Shoulders" },
            { 264100, 8201, 1, "Big Voodoo Mask" },
            { 264095, 8214, 1, "Wild Leather Helmet" },
            { 264097, 8217, 1, "Quickdraw Quiver" },
            { 264103, 8218, 1, "Thick Leather Ammo Pouch" },
        },
        Artisan = {
            { 264147, 15084, 1, "Wicked Leather Bracers" },
            { 264150, 15092, 1, "Runic Leather Bracers" },
            { 264151, 15071, 1, "Frostsaber Boots" },
            { 264145, 15053, 1, "Volcanic Breastplate" },
            { 264143, 15087, 1, "Wicked Leather Pants" },
            { 264144, 18258, 1, "Gordok Ogre Suit" },
            { 264146, 15094, 1, "Runic Leather Headband" },
            { 264148, 15075, 1, "Chimeric Vest" },
            { 264149, 15080, 1, "Heavy Scorpid Helm" },
        },
    },
    Tailoring = {
        Journeyman = {
            { 264052, 4313, 1, "Red Woolen Boots" },
            { 264053, 10048, 1, "Colorful Kilt" },
            { 264048, 6263, 1, "Blue Overalls" },
            { 264054, 6264, 1, "Greater Adept's Robe" },
            { 264051, 4317, 1, "Phoenix Pants" },
            { 264047, 5766, 1, "Lesser Wizard's Robe" },
            { 264049, 7048, 1, "Azure Silk Hood" },
            { 264055, 4321, 1, "Spider Silk Slippers" },
            { 264050, 4245, 1, "Small Silk Pack" },
        },
        Expert = {
            { 264115, 7061, 1, "Earthen Silk Belt" },
            { 264106, 7063, 1, "Crimson Silk Robe" },
            { 264109, 4329, 1, "Star Belt" },
            { 264110, 9998, 1, "Black Mageweave Vest" },
            { 264113, 10008, 1, "White Bandit Mask" },
            { 264112, 10052, 1, "Orange Martial Shirt" },
            { 264107, 10004, 1, "Shadoweave Robe" },
            { 264111, 10009, 1, "Red Mageweave Pants" },
            { 264104, 10050, 1, "Mageweave Bag" },
            { 264105, 10023, 1, "Shadoweave Gloves" },
            { 264108, 22246, 1, "Enchanted Mageweave Pouch" },
            { 264114, 10042, 1, "Cindercloth Robe" },
        },
        Artisan = {
            { 264155, 10036, 1, "Tuxedo Jacket" },
            { 264158, 10025, 1, "Shadoweave Mask" },
            { 264153, 14046, 1, "Runecloth Bag" },
            { 264160, 21340, 1, "Soul Pouch" },
            { 264159, 14141, 1, "Ghostweave Vest" },
            { 264157, 22251, 1, "Cenarion Herb Bag" },
            { 264154, 13864, 1, "Runecloth Boots" },
            { 264156, 14108, 1, "Felcloth Boots" },
            { 264152, 14130, 1, "Wizardweave Turban" },
        },
    },
}


ns.WRITS = {}
ns.writByTitle = {}
ns.writByItemID = {}
ns.writDeliveryByID = {}
ns.crateByID = {}
ns.crateByName = {}
ns.crateFillByID = {}
local professions = { "Alchemy", "Blacksmithing", "Engineering", "Leatherworking", "Tailoring" }
local ranks = { "Journeyman", "Expert", "Artisan" }
for _, trade in ipairs(professions) do
    for _, rank in ipairs(ranks) do
        for _, row in ipairs(RAW[trade][rank]) do
            local titleName = row[5] or row[4]
            local order = {
                staticID = row[1],
                item = row[2],
                count = row[3],
                label = row[4],
                title = "Craftsman's Writ: " .. titleName,
                trade = trade,
                rank = rank,
                rep = ns.WRIT_REP[rank],
            }
            ns.WRITS[#ns.WRITS + 1] = order
            ns.writByTitle[order.title] = order
            if order.staticID then ns.writByItemID[order.staticID] = order end
            if order.item then ns.writDeliveryByID[order.item] = true end
        end
    end
end
for _, crate in ipairs(ns.CRATES) do
    crate.fullName = "Waylaid Crate: " .. crate.name
    ns.crateByID[crate.id] = crate
    ns.crateByName[crate.fullName] = crate
    for _, bundle in ipairs(crate.bundles) do
        if bundle.id then
            local list = ns.crateFillByID[bundle.id]
            if not list then
                list = {}
                ns.crateFillByID[bundle.id] = list
            end
            list[#list + 1] = crate
        end
    end
end

-- Real writ itemID used for skips, done-today, and learned quest bindings.
function ns.WritKey(order)
    if not order then return nil end
    return order.staticID or order.foundID
end

