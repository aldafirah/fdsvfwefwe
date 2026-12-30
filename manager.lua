-- Hive Inspector 1.2 | Roblox (обычная игра, не Studio)
-- Вставить в LocalScript в StarterPlayer > StarterPlayerScripts.
-- Правый Shift сворачивает панель.
-- ВНИМАНИЕ: вне Studio чтение Script.Source заблокировано Roblox.
-- Видны имя/класс/путь/размер/атрибуты скриптов и ремоутов, но не их код.

local Run = game:GetService("RunService")
if not Run:IsClient() then
    warn("Hive Inspector работает только на клиенте.")
    return
end

local Players = game:GetService("Players")
local Me = Players.LocalPlayer
if not Me then return end
local myGui = Me:WaitForChild("PlayerGui", 15)
if not myGui then return end
local GUID = "HiveInspector_Live_1"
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

-- Пытается прочитать Source; вне Studio вернёт "" или ошибку.
local function trySource(obj)
    local ok, src = pcall(function() return obj.Source end)
    if ok and type(src) == "string" and #src > 0 then
        return src, true
    end
    return nil, false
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
        local src, ok = trySource(obj)
        if ok then
            local lines = select(2, src:gsub("\n", "")) + 1
            row.value = "["..obj.ClassName.." · "..lines.." строк · "..#src.." байт]"
        else
            -- В live-игре Source недоступен — показываем хотя бы класс и Disabled
            local dis = ""
            pcall(function() dis = obj.Disabled and " · Disabled" or "" end)
            row.value = "["..obj.ClassName..dis.." · код недоступен вне Studio]"
        end
        row.valueType = "Script"
    elseif obj:IsA("RemoteEvent") or obj:IsA("RemoteFunction") or obj:IsA("UnreliableRemoteEvent") then
        row.value = "["..obj.ClassName.."]"
        row.valueType = "Remote"
    elseif obj:IsA("BindableEvent") or obj:IsA("BindableFunction") then
        row.value = "["..obj.ClassName.."]"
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
            bits[#bits+1] = "#"..k
        end
    end
    row.summary = #bits>0 and table.concat(bits,"  ·  ") or "—"
    row.search = string.lower(path.." "..row.class.." "..row.summary)
    return row
end

local cache = {}
local fallback = {"Name","ClassName","Value","Text","Position","Size","CFrame","Color",
    "Orientation","Health","MaxHealth","Material","Image","ImageColor3","Texture",
    "Transparency","Anchored","Enabled","Visible","WorldPosition","CanTouch","CanCollide",
    "Disabled","RunContext"}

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
                    local src = tostring(v)
                    if #src == 0 then
                        data[name] = "[источник недоступен вне Studio — Roblox блокирует чтение Source]"
                    else
                        if #src > 200000 then src = src:sub(1, 200000) .. "\n-- [обрезано]" end
                        data[name] = src
                    end
                else
                    data[name] = value(v)
                end
            end
        end
    end
    if isScript then
        local src, ok = trySource(obj)
        if ok then
            if #src > 200000 then src = src:sub(1, 200000) .. "\n-- [обрезано]" end
            data["Source"] = src
        elseif data["Source"] == nil then
            data["Source"] = "[источник недоступен вне Studio]"
        end
    end
    return data, propertyList==fallback and "Базовые свойства" or "Доступные свойства"
end

local function compare(current, base, onlyChanges, scope, query)
    local out = {}
    local function take(r, old, status)
        if onlyChanges and not status then return end
        if scope~="Везде" and r.scope~=scope then return end
        local hay = r.search .. " " .. (old and old.search or "")
        for term in string.gmatch(string.lower(query),"%S+") do
            if not string.find(hay,term,1,true) then return end
        end
        out[#out+1]={row=r, old=old, status=status}
    end
    for id,r in pairs(current) do
        local old = base and base[id]
        local flag = nil
        if base then
            if not old then flag="+"
            elseif old.path~=r.path or old.summary~=r.summary or old.valueType~=r.valueType then flag="~" end
        end
        take(r,flag=="~" and old or nil,flag)
    end
    if base then
        for id,r in pairs(base) do
            if not current[id] then take(r,nil,"-") end
        end
    end
    local function rank(r)
        if r.value ~= nil then return 1 end
        if r.attributes then return 2 end
        if r.position then return 3 end
        return 4
    end
    table.sort(out,function(a,b)
        local x,y=rank(a.row),rank(b.row)
        if x~=y then return x<y end
        if a.row.path~=b.row.path then return a.row.path<b.row.path end
        return a.row.id<b.row.id
    end)
    return out
end

local function pack(item)
    local r=serial(item.row)
    r.status=item.status
    if item.old then r.before=serial(item.old) end
    return r
end

local function chunks(items, withDetails)
    local strings, groups, size={}, {}, 0
    local function add()
        groups[#groups+1]="["..table.concat(strings,",").."]"
        strings,size={},0
    end
    for _,item in ipairs(items) do
        local data=pack(item)
        if withDetails and item.status~="-" then
            data.properties,data.propertyMode=details(item.row)
        end
        local encoded=Http:JSONEncode(data)
        if size+#encoded+1>10500 and #strings>0 then add() end
        strings[#strings+1]=encoded
        size=size+#encoded+1
    end
    if #strings>0 or #groups==0 then add() end
    return groups
end

-- Интерфейс
local function make(cls,parent,props)
    local obj=Instance.new(cls)
    for key,v in pairs(props) do obj[key]=v end
    obj.Parent=parent
    return obj
end
local function rgb(hex) return Color3.fromHex(hex) end
local C={bg=rgb("101923"),panel=rgb("192734"),line=rgb("304353"),chip=rgb("243847"),
    f=rgb("F0F6FB"),muted=rgb("A7BBCB"),orange=rgb("FFD486"),mint=rgb("78E5BD"),red=rgb("FF9D9A")}
window=make("ScreenGui",myGui,{Name=GUID,DisplayOrder=90,ResetOnSpawn=false,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
local function corner(gui,r) make("UICorner",gui,{CornerRadius=UDim.new(0,r)}) end
local function box(parent,x,y,w,h,bg)
    local a=make("Frame",parent,{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),
        BackgroundColor3=bg,BorderSizePixel=0})
    corner(a,10)
    return a
end
local function label(parent,x,y,w,h,s,sz,tone,strong)
    return make("TextLabel",parent,{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),
        BackgroundTransparency=1,Text=s,TextSize=sz,TextColor3=tone,
        Font=strong and Enum.Font.GothamBold or Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left,
        TextTruncate=Enum.TextTruncate.AtEnd,RichText=false})
end
local function button(parent,x,y,w,h,s,callback)
    local a=make("TextButton",parent,{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),
        BackgroundColor3=C.chip,BorderSizePixel=0,Text=s,Font=Enum.Font.GothamMedium,TextSize=14,TextColor3=C.f})
    corner(a,7)
    a.Activated:Connect(callback)
    return a
end
local function mark(b,on)
    b.BackgroundColor3=on and C.mint or C.chip
    b.TextColor3=on and C.bg or C.f
end
local panel=box(window,0,0,736,574,C.bg)
panel.AnchorPoint=Vector2.new(1,0)
panel.Position=UDim2.new(1,-12,0,10)
make("UIStroke",panel,{Color=C.line,Thickness=1})
local scale=make("UIScale",panel,{Scale=1})
local function fit()
    local cam=workspace.CurrentCamera
    if cam then
        local v=cam.ViewportSize
        scale.Scale=math.max(0.3,math.min(1,(v.X-24)/736,(v.Y-88)/574))
    end
end
fit()
local bar=label(panel,20,9,330,30,"Пасека   /   Инспектор значений",18,C.orange,true)
local state=label(panel,354,9,279,30,"LIVE    /    КЛИЕНТ",13,C.muted,true)
local opener
local function fold()
    folded=not folded
    panel.Visible=not folded
    opener.Visible=folded
end
opener=button(window,12,12,174,36,"Открыть инспектор",fold)
opener.Name="Open"
opener.Visible=false
button(panel,640,9,36,28,"—",fold)
local keysConnection
local function close()
    if not alive then return end
    alive=false
    if keysConnection then keysConnection:Disconnect() end
    window:Destroy()
end
button(panel,682,9,36,28,"×",close)
local search=make("TextBox",panel,{Position=UDim2.fromOffset(18,50),Size=UDim2.fromOffset(612,35),
    BackgroundColor3=C.panel,ClearTextOnFocus=false,TextColor3=C.f,PlaceholderColor3=C.muted,
    PlaceholderText="Поиск: LocalScript, ModuleScript, Remote, Value, Attribute…",
    Text="",TextSize=14,Font=Enum.Font.Gotham,TextXAlignment=Enum.TextXAlignment.Left,BorderSizePixel=0})
corner(search,7)
make("UIPadding",search,{PaddingLeft=UDim.new(0,11),PaddingRight=UDim.new(0,8)})
button(panel,638,50,80,35,"Сброс",function() search.Text="" end)
local tabs={}
for i,name in ipairs(order) do
    tabs[i]=button(panel,18+(i-1)*96,94,90,30,name,function()
        tab=i
        page=1
        rebuild()
    end)
end
local auto, compareButton, refresh, anchor, scan
refresh=button(panel,501,94,106,30,"Обновить",function() scan(false) end)
auto=button(panel,613,94,105,30,"Авто · 2 с",function()
    follow=not follow
    mark(auto,follow)
    if follow then scan(false) end
end)
label(panel,22,130,351,22,"ОБЪЕКТ   /   ПУТЬ",11,C.muted,true)
label(panel,392,130,316,22,"ЗНАЧЕНИЕ    •    НАЖМИ ДЛЯ СВОЙСТВ",11,C.muted,true)
local rows={}
local openData
for i=1,PAGE do
    local j=i
    local r=button(panel,18,154+(i-1)*36,700,34,"",function()
        local item=results[(page-1)*PAGE+j]
        if item then openData({item},true) end
    end)
    r.BackgroundColor3=i%2==0 and C.bg or C.panel
    rows[i]={button=r,path=label(r,7,1,355,32,"",13,C.f,false),
        value=label(r,374,1,316,32,"",13,C.mint,false)}
end
local count=label(panel,20,483,340,28,"",13,C.muted,false)
button(panel,371,483,43,28,"‹",function() page=math.max(1,page-1) redraw() end)
local pageText=label(panel,420,483,92,28,"",13,C.f,true)
pageText.TextXAlignment=Enum.TextXAlignment.Center
button(panel,518,483,43,28,"›",function() page=page+1 redraw() end)
button(panel,570,483,148,28,"Результаты JSON",function() openData(results,false) end)
anchor=button(panel,18,525,153,32,"Запомнить",function() scan(true) end)
compareButton=button(panel,179,525,148,32,"Изменения",function()
    if not baseline then state.Text="Сначала запомни значения" return end
    diff=not diff
    page=1
    if diff then scan(false) else rebuild() end
end)
local info=label(panel,341,525,381,32,"Правый Shift сворачивает • Source только в Studio",13,C.muted,false)

redraw=function()
    local pages=math.max(1,math.ceil(#results/PAGE))
    page=math.min(pages,math.max(1,page))
    pageText.Text=page.." / "..pages
    count.Text=("Найдено %d%s%s"):format(#results,capHit and "   •   лимит 30 000" or "",missed>0 and ("   •   пропусков "..missed) or "")
    for i,b in ipairs(tabs) do mark(b,i==tab) end
    mark(compareButton,diff)
    mark(auto,follow)
    for i,r in ipairs(rows) do
        local item=results[(page-1)*PAGE+i]
        r.button.Visible=item~=nil
        if item then
            local row=item.row
            local path=row.path
            if utf8.len(path) and utf8.len(path)>41 then path="…"..string.sub(path,utf8.offset(path,-40)) end
            r.path.Text=(item.status and item.status.."  " or "")..path
            r.value.Text=item.old and item.old.summary.."  →  "..row.summary or row.summary
            r.value.TextColor3=item.status=="-" and C.red or (item.old and C.orange or C.mint)
        end
    end
    if baseline then info.Text="+ новый     ~ изменён     - исчез     •     к снимку "..baseline.clock end
end
rebuild=function()
    results=compare(byID,baseline and baseline.rows,diff,order[tab],search.Text)
    redraw()
end
local queryId=0
search:GetPropertyChangedSignal("Text"):Connect(function()
    queryId=queryId+1
    local id=queryId
    task.delay(0.18,function()
        if alive and id==queryId then page=1 rebuild() end
    end)
end)

detail=box(panel,8,46,720,516,C.bg)
detail.ZIndex=5
detail.Visible=false
local title=label(detail,12,7,600,30,"",15,C.orange,true)
local scroll=make("ScrollingFrame",detail,{Position=UDim2.fromOffset(10,44),Size=UDim2.fromOffset(700,404),
    ScrollBarThickness=6,CanvasSize=UDim2.fromOffset(0,0),AutomaticCanvasSize=Enum.AutomaticSize.Y,
    ScrollingDirection=Enum.ScrollingDirection.Y,BackgroundColor3=C.panel,BorderSizePixel=0})
local area=make("TextBox",scroll,{Position=UDim2.fromOffset(0,0),Size=UDim2.new(1,-10,0,395),
    AutomaticSize=Enum.AutomaticSize.Y,
    BackgroundColor3=C.panel,BorderSizePixel=0,TextColor3=C.f,TextSize=13,Font=Enum.Font.Code,
    TextXAlignment=Enum.TextXAlignment.Left,TextYAlignment=Enum.TextYAlignment.Top,
    TextWrapped=true,MultiLine=true,ClearTextOnFocus=false,ClipsDescendants=true,Text=""})
corner(area,7)
make("UIPadding",area,{PaddingTop=UDim.new(0,9),PaddingLeft=UDim.new(0,9),PaddingRight=UDim.new(0,9)})
local parts,part,caption={},1,""
local function showPart(n)
    part=math.max(1,math.min(n,#parts))
    area.Text=parts[part] or ""
    scroll.CanvasPosition=Vector2.new(0,0)
    title.Text=caption.."  •  JSON  "..part.." / "..#parts
end
button(detail,614,7,95,30,"Назад",function()
    detail.Visible=false
    parts={}
    area.Text=""
end)
button(detail,10,462,46,33,"‹",function() showPart(part-1) end)
button(detail,62,462,46,33,"›",function() showPart(part+1) end)
button(detail,118,462,127,33,"Выделить",function()
    area:CaptureFocus()
    task.defer(function()
        if not alive or not detail.Visible then return end
        area.CursorPosition=#area.Text+1
        area.SelectionStart=1
    end)
end)
label(detail,261,462,452,33,"Ctrl+C  •  Каждую часть можно копировать отдельно",13,C.muted,false)
openData=function(items,individual)
    if #items==0 then return end
    caption=individual and (items[1].row.class.."  ·  "..items[1].row.path) or ("По фильтру  ·  "..#items.." объектов")
    local ok,packed=pcall(chunks,items,individual)
    if not ok then state.Text="Ошибка формирования JSON" return end
    parts=packed
    detail.Visible=true
    showPart(1)
end

local function walk()
    local total,failures=0,0
    local found,excluded={}, {}
    for _,p in ipairs(Players:GetPlayers()) do
        if p~=Me and p.Character then excluded[p.Character]=true end
    end
    excluded[window]=true
    local queues={}
    for _,r in ipairs(roots) do
        local root=r[1]
        queues[#queues+1]={root=root,scope=r[2],first=1,last=1,
            [1]={root,root==Me and "LocalPlayer" or root.Name}}
    end
    local remaining=true
    while remaining do
        remaining=false
        for _,todo in ipairs(queues) do
          if todo.first<=todo.last then
            remaining=true
            if not alive then return end
            local root,scope=todo.root,todo.scope
            local node=todo[todo.first]
            todo[todo.first]=nil
            todo.first=todo.first+1
            local obj,path=node[1],node[2]
            if not excluded[obj] and (obj==root or not skip(obj)) and not (scope=="Игрок" and obj==myGui) then
                if total>=LIMIT then return found,true,failures end
                total=total+1
                local ok,row=pcall(capture,obj,scope,path)
                if ok then found[row.id]=row else failures=failures+1 end
                for _,child in ipairs(obj:GetChildren()) do
                    todo.last=todo.last+1
                    todo[todo.last]={child,path.."."..clean(child.Name,140)}
                end
                if total%220==0 then task.wait() end
            end
          end
        end
    end
    return found,false,failures
end
scan=function(pin)
    if busy then
        state.Text="Дождись конца снимка"
        return
    end
    busy=true
    state.Text="Читаю игровые данные…"
    task.spawn(function()
        local ok,snap,limited,errors=pcall(walk)
        busy=false
        if not alive then return end
        if not ok or not snap then state.Text="Ошибка снимка. Повтори." return end
        byID,capHit,missed=snap,limited,errors
        scanId=scanId+1
        if pin then
            baseline={rows=byID,clock=os.date("%H:%M:%S")}
            diff=false
            page=1
        end
        state.Text="LIVE   /   "..os.date("%H:%M:%S").."   ·   #"..scanId
        rebuild()
    end)
end
keysConnection=Keys.InputBegan:Connect(function(input,processed)
    if not processed and input.KeyCode==Enum.KeyCode.RightShift then fold() end
end)
window.Destroying:Connect(function()
    alive=false
    if keysConnection then keysConnection:Disconnect() end
end)
redraw()
scan(false)
task.spawn(function()
    local elapsed=0
    while alive do
        task.wait(0.5)
        if not alive then break end
        fit()
        elapsed=elapsed+0.5
        if elapsed>=INTERVAL then
            elapsed=0
            if follow and not folded and not detail.Visible and not busy then scan(false) end
        end
    end
end)
