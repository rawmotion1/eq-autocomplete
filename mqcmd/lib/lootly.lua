--[[
  Lootly (SpecialEd's Lua looter) commands, from its RedGuides page (resources/lootly.2196) and
  what its author and players use in its discussion thread (threads/lootly.78705): on/off, reload,
  log, set and ini are not on the page. Hand-made; edit freely.

  Lootly unloads MQ2AutoLoot when it starts and takes over its /setitem, so its /setitem replaces
  MQ2AutoLoot's here (init.lua keeps MQ2AutoLoot's syntax after Lootly's). Preferences are written
  as the page writes them (Keep, Class|#|WAR,BRD...).
]]
local opt = function(...) return { alt = { { ... } }, o = 1 } end

local onOff = { alt = { { 'on' }, { 'off' } } }
local dry = opt({ k = 'dry', d = 'Only show what it would do.' })

return {
    ['/lootly'] = {
        p = 'Lootly', d = 'Lootly: loots, sells and cleans up by your item preferences.',
        s = { '/lootly on | off', '/lootly sell [dry]', '/lootly cleanup [dry]', '/lootly raidloot on | off',
            '/lootly sort', '/lootly reload', '/lootly log <level>', '/lootly set <setting> <value>',
            '/lootly convert <autoloot loot.ini>', '/lootly ini <loot file>' },
        g = {
            { { k = 'on', d = 'Turns looting on.' } },
            { { k = 'off', d = 'Turns looting off (to hand out loot yourself).' } },
            { { k = 'sell', d = 'Sells items marked Sell to the targeted merchant.' }, dry },
            { { k = 'cleanup', d = 'Destroys items in your bags marked Destroy.' }, dry },
            { { k = 'raidloot', d = 'Loots in a raid. Turned off whenever you join or leave one.' }, onOff },
            { { k = 'sort', d = 'Sorts Lootly_Loot.ini (sections and keys).' } },
            { { k = 'reload', d = 'Reads the ini files again after you edit them.' } },
            { { k = 'log', d = 'How much it says: info (default), or debug to see why it leaves an item.' },
                { alt = {
                    { { k = 'debug', d = 'Everything, with the line it comes from.' } },
                    { { k = 'info', d = 'It worked or it failed (the default).' } },
                    { 'trace' }, { 'warn' }, { 'error' }, { 'fatal' },
                } } },
            { { k = 'set', d = 'Changes a setting in Lootly.ini.' },
                { alt = {
                    { { k = 'DistributeDelay', d = 'Wait before it hands out loot (time to do it yourself).' } },
                    { { k = 'NewItemDelay', d = 'Wait on a new item before it is looted.' } },
                    { { k = 'DanNetDelay', d = 'DanNet query delay (ms, default 150).' } },
                    { { v = 'setting' } },
                } }, { v = 'value' } },
            { { k = 'convert', d = "Converts MQ2AutoLoot's Loot.ini to Lootly's format." }, { v = 'autoloot loot.ini' } },
            { { k = 'ini', d = 'Uses another loot file, in the MacroQuest config folder.' }, { v = 'loot file' } },
        },
    },
    ['/setitem'] = {
        p = 'Lootly', d = 'Sets the loot preference for the item on your cursor, or a named item (Lootly, MQ2AutoLoot).',
        s = { '/setitem <Keep | Keep|# | Class|#|WAR,BRD,CLR | Sell | Destroy | Ignore> ["item name"]' },
        g = {
            { { alt = {
                { { k = 'Keep', d = 'Loot it and keep it.' } },
                { { k = 'Sell', d = 'Loot it, for /lootly sell.' } },
                { { k = 'Destroy', d = 'Leave it; /lootly cleanup destroys any in your bags.' } },
                { { k = 'Ignore', d = 'Leave it.' } },
                { { v = 'Keep|#' } }, { { v = 'Class|#|classes' } },
            } }, opt({ v = 'loot item', q = 1 }) },
        },
    },
}
