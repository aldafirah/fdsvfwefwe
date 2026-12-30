-- Hive Inspector 1.1 | Roblox Studio, клиент во время Play
-- Модификация: показывает скрипты, ремоуты и дополнительные сервисы для изучения устройства игры.
-- ВАЖНО: с клиента видны только реплицированные данные. ServerScriptService/ServerStorage
-- и серверные Script недоступны — это ограничение Roblox.
-- Вставить в LocalScript в StarterPlayer > StarterPlayerScripts.
-- Правый Shift сворачивает панель.

local Run = game:GetService("RunService")
if not Run:IsStudio() or not Run:IsClient() then
    warn("Hive Inspector работает в Roblox Studio в режиме Play на клиенте.")
    return
end

local Players = game:GetService("Players")
local Me = Players.LocalPlayer
if not Me then return end
local myGui = Me:WaitForChild("PlayerGui", 15)
if not myGui then return end
local GUID = "HiveInspector_Studio_2"
if myGui:FindFirstChild(GUID) then return end
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local Keys = game:GetService("UserInputService")
local okReflect, Reflection = pcall(function() return game:GetService("ReflectionService") end)
if not okReflect then Reflection = nil end

local PAGE, INTERVAL, LIMIT = 9, 2, 30000

local function safeService(name)
    local ok, s = pcall(function() return game:GetService(name) end)
    return ok and s or nil
end

-- НОВОЕ: добавлены сервисы для более полного обзора плейса.
local roots = {
    {Me,"Игрок"},
    {workspace,"Мир"},
    {RS,"Общие"},
    {myGui,"Экран"},
}
for _, name in ipairs({
    "Lighting","ReplicatedFirst","Teams","SoundService","StarterGui",
    "ServerScriptService","ServerStorage"
}) do
    local s = safeService(name)
    if s then roots[#roots+1] = {s,"Общие"} end
end

local order = {"Везде","Игрок","Мир","Общие","Экран"}
local alive, folded, busy, follow, diff = true, false, false, false, false
local scanId, nextID, tab, page = 0, 0, 1, 1
local idByInstance = setmetatable({}, {__mode="k"})
local byID, baseline, results = {}, nil, {}
local capHit, missed = false, 0
local window, detail, redraw, rebuild

local function idFor(obj)
    local id = idByInstance[obj]
    if not id then
        nextID = nextID + 1
        id = nextID
        idByInstance[obj] = id
    end
    return id
end

local function clean(v, limit)
    local s = tostring(v)
    if not utf8.len(s) then return "[двоичные данные]" end
    s = s:gsub("[%c]+"," ")
    if #s > limit then
        local last = utf8.offset(s, 0, limit + 1)
        s = s:sub(1, (last or 1) - 1) .. "…"
    end
    return s
end

local function protected(s)
    local k = string.lower(s):gsub("[^%w]", "")
    return k:find("password",1,true) or k:find("secret",1,true)
        or k:find("webhook",1,true) or k:find("apikey",1,true)
        or k:find("accesstoken",1,true) or k:find("refreshtoken",1,true)
        or k:find("authtoken",1,true) or k:find("authorization",1,true)
        or k:find("cookie",1,true) or k:find("privatekey",1,true)
        or k:find("sessionid",1,true) or k:find("discordid",1,true)
        or k:find("chatwindow",1,true) or k=="chat" or k=="chatbar"
end

local function value(v)
    local kind = typeof(v)
    if kind == "boolean" then return v end
    if kind == "number" and math.abs(v) < math.huge then return v end
    if kind == "nil" then return "(nil)" end
    if kind == "Instance" then
        local path = v:GetFullName()
        if protected(path) or v:IsA("LuaSourceContainer") or v:IsA("Player") then return "[скрыто]" end
        return clean(path,320)
    end
    if kind == "string" and (v:find("https?://") or protected(v) or (#v>=96 and not v:find("%s"))) then
        return "[строка скрыта]"
    end
    return clean(v,680)
end

-- ИЗМЕНЕНО: больше не пропускаем скрипты и ремоуты.
local function skip(obj)
    return obj==window or obj==script or obj.Name==GUID or protected(obj.Name)
        or obj:IsA("PlayerScripts")
        or obj:IsA("TextBox") or obj:IsA("Camera") or obj:IsA("Sound")
end

local function round(v) return math.floor(v*100+0.5)/100 end
local function sortedKeys(dict)
    local out = {}
    for key in pairs(dict) do out[#out+1] = key end
    table.sort(out)
    return out
end

local function serial(row)
    local x = {id=row.id, path=row.path, scope=row.scope, class=row.class,
        position=row.position, attributes=row.attributes, tags=row.tags,
        value=row.value, valueType=row.valueType}
    if row.status then x.status=row.status end
    if row.before then x.before=row.before end
    return x
end

local function capture(obj, scope, path)
    local row = {ref=obj,id=idFor(obj),path=path,scope=scope,class=obj.ClassName}
    local bits = {}
    if obj:IsA("ValueBase") then
        local v = obj.Value
        row.value, row.valueType = value(v), typeof(v)
    elseif obj:IsA("TextLabel") or obj:IsA("TextButton") then
        row.value, row.valueType = value(obj.Text), "Text"
    elseif obj:IsA("Decal") or obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
        local raw = obj:IsA("Decal") and obj.Texture or obj.Image
        if type(raw)=="string" and raw~="" then
            local asset = raw:match("rbxassetid://(%d+)") or raw:match("[?&]id=(%d+)")
            row.value, row.valueType = asset and ("rbxassetid://"..asset) or value(raw), "Image"
        end
    elseif obj:IsA("LuaSourceContainer") then
        -- НОВОЕ: сводка по скрипту (класс, строки, размер)
        local ok, src = pcall(function() return obj.Source end)
        if ok and type(src) == "string" then
            local lines = select(2, src:gsub("\n", "")) + 1
            row.value = "[" .. obj.ClassName .. " · " .. lines .. " строк · " .. #src .. " байт]"
            row.valueType = "Script"
        else
            row.value = "[" .. obj.ClassName .. " · источник недоступен]"
            row.valueType = "Script"
        end
    elseif obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") or obj:IsA("UnreliableRemoteEvent") then
        -- НОВОЕ: ремоуты — ключ к пониманию протокола
        row.value = "[" .. obj.ClassName .. "]"
        row.valueType = "Remote"
    elseif obj:IsA("BindableEvent") or obj:IsA("BindableFunction") then
        row.value = "[" .. obj.ClassName .. "]"
        row.valueType = "Bindable"
    end
    if row.value ~= nil then bits[#bits+1] = tostring(row.value) end
    local p
    if obj:IsA("BasePart") then p=obj.Position
    elseif obj:IsA("Attachment") then p=obj.WorldPosition
    elseif obj:IsA("Model") then p=obj:GetPivot().Position end
    if p then
        row.position = {x=round(p.X),y=round(p.Y),z=round(p.Z)}
        bits[#bits+1] = ("XYZ  %.2f  %.2f  %.2f"):format(p.X,p.Y,p.Z)
    end
    local attrs = obj:GetAttributes()
    for _,k in ipairs(sortedKeys(attrs)) do
        if not protected(k) then
            row.attributes = row.attributes or {}
            local v = value(attrs[k])
            row.attributes[k] = v
            bits[#bits+1] = k.."="..tostring(v)
        end
    end
    local tags = obj:GetTags()
    table.sort(tags)
    for _,k in ipairs(tags) do
        if not protected(k) then
            row.tags=row.tags or {}
            table.insert(row.tags,k)
            bits[#bits+1]="#"..k
        end
    end
    row.summary = #bits>0 and table.concat(bits,"  ·  ") or "—"
    row.search = string.lower(path.." "..row.class.." "..row.summary)
    return row
end

local cache = {}
local fallback = {"Name","ClassName","Value","Text","Position","Size","CFrame","Color",
    "Orientation","Health","MaxHealth","Material","Image","ImageColor3","Texture",
    "Transparency","Anchored","Enabled","Visible","WorldPosition","CanTouch","CanCollide"}

local function details(row)
    local obj = row.ref
    if not obj or not obj.Parent then return {}, "Объект удалён или выгружен" end
    if skip(obj) then return {}, "Объект исключён" end
    local isScript = obj:IsA("LuaSourceContainer")
    local propertyList = cache[obj.ClassName]
    if not propertyList then
        local names = {}
        if Reflection then
            local success, list = pcall(function()
                return Reflection:GetPropertiesOfClass(obj.ClassName)
            end)
            if success and type(list)=="table" then
                for _,d in ipairs(list) do
                    if d.Name and (not d.Permits or d.Permits.Read) and
                        not (d.Display and d.Display.DeprecationMessage) then
                        table.insert(names, d.Name)
                    end
                end
            end
        end
        if #names==0 then names=fallback end
        propertyList=names
        cache[obj.ClassName]=names
    end
    local data={}
    for _,name in ipairs(propertyList) do
        local skipProp = name=="Parent" or name=="ScriptGuid" or protected(name)
        if name=="Source" and not isScript then skipProp = true end
        if not skipProp then
            local ok,v = pcall(function() return obj[name] end)
            if ok and v~=nil and type(v)~="function" and typeof(v)~="RBXScriptSignal"
                and typeof(v)~="Instance" and type(v)~="table" then
                if name == "Source" and isScript then
                    -- НОВОЕ: исходник сохраняется с переносами строк
                    local src = tostring(v)
                    if #src > 200000 then src = src:sub(1, 200000) .. "\n-- [обрезано]" end
                    data[name] = src
                else
                    data[name] = value(v)
                end
            end
        end
    end
    -- НОВОЕ: гарантируем Source для скриптов, даже если Reflection его не вернул
    if isScript and data["Source"] == nil then
        local ok, src = pcall(function() return obj.Source end)
        if ok and type(src) == "string" then
            if #src > 200000 then src = src:sub(1, 200000) .. "\n-- [обрезано]" end
            data["Source"] = src
        end
    end
    return data, propertyList==fallback and "Базовые свойства" or "Доступные свойства"
end

-- ... далее без изменений: compare, pack, chunks, UI, walk, scan, keysConnection ...
-- (вставь оставшуюся часть из оригинала 1.0 между этой строкой и `redraw()`/`scan()`)
