-- Catalog keys are the original Italian display strings. Never translate item IDs or metadata.
InvLocale = {}
local L = InvLocale
local function read(name)
    local file = LoadResourceFile(GetCurrentResourceName(), 'locales/' .. name .. '.json')
    local ok, data = pcall(json.decode, file or '')
    if ok and type(data) == 'table' then return data end
    print('[arcane_inventory] Invalid or missing catalog: ' .. name)
    return {}
end

local languages = read('languages')
local function valid(code)
    return type(code) == 'string' and code:match('^[a-z][a-z0-9%-]*$') and languages[code] ~= nil
end
local default = valid(InvConfig.Locale) and InvConfig.Locale or 'en'
local fallback = valid(InvConfig.FallbackLocale) and InvConfig.FallbackLocale or 'en'
local cache, preferred = {}, {}
local function catalog(code)
    if cache[code] then return cache[code] end
    local dict = {}
    if code ~= fallback then
        for k, v in pairs(catalog(fallback)) do dict[k] = v end
    end
    for k, v in pairs(read(code)) do
        if type(v) == 'string' and v ~= '' then dict[k] = v end
    end
    cache[code] = dict
    return dict
end

-- Some framework callbacks deliver already formatted messages. Match only whole
-- known templates, preserving values and the original order of placeholders.
local templates = {}
for key in pairs(catalog(fallback)) do
    if key:find('%%[sd]') and key ~= '%dx %s' then
        local pattern = key:gsub('%%%%', '\1'):gsub('%%s', '\2'):gsub('%%d', '\3')
        pattern = pattern:gsub('([%^%$%(%)%%%.%[%]%*%+%-%?])', '%%%1')
        pattern = pattern:gsub('\1', '%%%%'):gsub('\2', '(.-)'):gsub('\3', '(%%d+)')
        templates[#templates + 1] = { key = key, pattern = '^' .. pattern .. '$' }
    end
end
table.sort(templates, function(a,b) return #a.key > #b.key end)

local current = default
-- Cache the most recent formatted world prompt (drawn every frame).
local lastPrompt, lastCode, lastOutput
function L.prompt(value)
    if value ~= lastPrompt or current ~= lastCode then
        lastPrompt, lastCode, lastOutput = value, current, L.text(value)
    end
    return lastOutput
end
function L.text(value, src)
    if type(value) ~= 'string' or value == '' then return value end
    local code = src and preferred[tonumber(src)] or current
    local dict = catalog(code)
    if dict[value] then return dict[value] end
    local prefix, body = value:match('^(%S+ )(.+)$')
    if not prefix or prefix:byte() < 128 then prefix, body = '', value end
    if dict[body] then return prefix .. dict[body] end
    if #body > 1024 then return value end
    for _, spec in ipairs(templates) do
        local args = {body:match(spec.pattern)}
        if args[1] then
            local index = 0
            local result = dict[spec.key]:gsub('%%[sd%%]', function(token)
                if token == '%%' then return '%' end
                index = index + 1
                local arg = args[index]
                return dict[arg] or arg or token
            end)
            return prefix .. result
        end
    end
    return value
end

if IsDuplicityVersion() then
    RegisterNetEvent('arcane_inventory:locale', function(code)
        if valid(code) then preferred[source] = code end
    end)
    AddEventHandler('playerDropped', function() preferred[source] = nil end)
    return
end

local saved = GetResourceKvpString('inventory:language')
if valid(saved) then current = saved end
RegisterNUICallback('inventoryLocale', function(data, cb)
    if valid(data.code) then
        current = data.code
        SetResourceKvp('inventory:language', current)
    end
    TriggerServerEvent('arcane_inventory:locale', current)
    cb({ code = current, languages = languages, messages = catalog(current) })
end)

function L.notify(data)
    data.title = L.text(data.title)
    data.description = L.text(data.description)
    return lib.notify(data)
end
