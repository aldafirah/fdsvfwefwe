-- Place File Manager 1.0 | Файловый менеджер для Roblox Studio (только чтение)
-- Запуск: вставить в Command Bar в режиме редактирования (не во время Play).
-- Постоянная установка: вставить в Script, ПКМ -> Save as Local Plugin...

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	warn("Place File Manager работает только в Roblox Studio.")
	return
end

local Selection = game:GetService("Selection")
local ScriptEditorService = game:GetService("ScriptEditorService")

local function getSvc(name)
	local ok, svc = pcall(function() return game:GetService(name) end)
	return ok and svc or nil
end

local ROOTS = {
	{key = "ServerScriptService", label = "ServerScriptService", obj = getSvc("ServerScriptService")},
	{key = "ServerStorage", label = "ServerStorage", obj = getSvc("ServerStorage")},
	{key = "ReplicatedStorage", label = "ReplicatedStorage", obj = getSvc("ReplicatedStorage")},
	{key = "ReplicatedFirst", label = "ReplicatedFirst", obj = getSvc("ReplicatedFirst")},
	{key = "StarterPlayer", label = "StarterPlayer", obj = getSvc("StarterPlayer")},
	{key = "StarterGui", label = "StarterGui", obj = getSvc("StarterGui")},
	{key = "StarterPack", label = "StarterPack", obj = getSvc("StarterPack")},
	{key = "Workspace", label = "Workspace", obj = workspace},
	{key = "Lighting", label = "Lighting", obj = getSvc("Lighting")},
	{key = "Teams", label = "Teams", obj = getSvc("Teams")},
	{key = "SoundService", label = "SoundService", obj = getSvc("SoundService")},
}

local plg = plugin
if not plg then
	local ok, pm = pcall(function() return PluginManager() end)
	if ok and pm then plg = pm:CreatePlugin() end
end
if not plg then
	warn("Не удалось получить объект Plugin.")
	return
end

if _G.PlaceFM_Conns then
	for _, c in ipairs(_G.PlaceFM_Conns) do
		pcall(function() c:Disconnect() end)
	end
end
local conns = {}
_G.PlaceFM_Conns = conns
local function track(c)
	conns[#conns + 1] = c
	return c
end

local WIDGET_ID = "PlaceFileManager_Studio_v1"
local widget = _G.PlaceFM_Widget
local reused = false
if widget then
	reused = pcall(function()
		widget:ClearAllChildren()
		widget.Title = "Файловый менеджер плейса"
		widget.Enabled = true
	end)
end
if not reused then
	local info = DockWidgetPluginGuiInfo.new(
		Enum.InitialDockState.Float,
		true,
		true,
		1040,
		660,
		680,
		440
	)
	local ok, w = pcall(function()
		return plg:CreateDockWidgetPluginGuiAsync(WIDGET_ID, info)
	end)
	if not ok or not w then
		w = plg:CreateDockWidgetPluginGui(WIDGET_ID, info)
	end
	widget = w
	widget.Name = WIDGET_ID
	widget.Title = "Файловый менеджер плейса"
	_G.PlaceFM_Widget = widget
end

-- Если сохранено как Local Plugin, добавляем кнопку на вкладку Plugins
if plugin then
	local okTb, toolbar = pcall(function() return plugin:CreateToolbar("Place Explorer") end)
	if okTb and toolbar then
		local btn = toolbar:CreateButton("Файловый менеджер", "Открыть файловый менеджер плейса", "rbxassetid://6031280882")
		track(btn.Click:Connect(function()
			widget.Enabled = not widget.Enabled
		end))
	end
end

-- Палитра и хелперы UI
local function rgb(hex) return Color3.fromHex(hex) end
local C = {
	bg = rgb("111821"),
	panel = rgb("18222F"),
	card = rgb("1F2C3D"),
	hover = rgb("28384D"),
	line = rgb("2F4156"),
	text = rgb("EEF4FA"),
	muted = rgb("9AB0C6"),
	amber = rgb("FFD27D"),
	mint = rgb("7BE0B8"),
	blue = rgb("80BFFF"),
	purple = rgb("C7A6FF"),
	red = rgb("FF9595"),
}

local function make(cls, parent, props)
	local inst = Instance.new(cls)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end
local function corner(p, r) return make("UICorner", p, {CornerRadius = UDim.new(0, r)}) end
local function stroke(p, col) return make("UIStroke", p, {Color = col or C.line, Thickness = 1}) end
local function pad(p, l, r, t, b)
	return make("UIPadding", p, {
		PaddingLeft = UDim.new(0, l or 6),
		PaddingRight = UDim.new(0, r or 6),
		PaddingTop = UDim.new(0, t or 4),
		PaddingBottom = UDim.new(0, b or 4),
	})
end
local function mkBtn(parent, txt, pos, size, bg, tc, ts)
	local b = make("TextButton", parent, {
		Position = pos, Size = size, BackgroundColor3 = bg or C.card,
		BorderSizePixel = 0, Text = txt, TextColor3 = tc or C.text,
		Font = Enum.Font.GothamMedium, TextSize = ts or 12,
		AutoButtonColor = true,
	})
	corner(b, 5)
	return b
end
local function mkLabel(parent, txt, pos, size, tc, ts, bold, align)
	return make("TextLabel", parent, {
		Position = pos, Size = size, BackgroundTransparency = 1,
		Text = txt, TextColor3 = tc or C.text, TextSize = ts or 12,
		Font = bold and Enum.Font.GothamBold or Enum.Font.Gotham,
		TextXAlignment = align or Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd, RichText = false,
	})
end

-- Вспомогательные функции классификации и текста
local function isComm(obj)
	return obj:IsA("RemoteEvent") or obj:IsA("UnreliableRemoteEvent")
		or obj:IsA("RemoteFunction") or obj:IsA("BindableEvent") or obj:IsA("BindableFunction")
end
local function isScript(obj) return obj:IsA("LuaSourceContainer") end

local function getBadge(obj)
	if obj:IsA("Script") then return "[S]", C.purple end
	if obj:IsA("LocalScript") then return "[L]", C.mint end
	if obj:IsA("ModuleScript") then return "[M]", C.amber end
	if obj:IsA("RemoteEvent") or obj:IsA("UnreliableRemoteEvent") then return "[RE]", C.blue end
	if obj:IsA("RemoteFunction") then return "[RF]", C.blue end
	if obj:IsA("BindableEvent") or obj:IsA("BindableFunction") then return "[BE]", C.blue end
	if obj:IsA("Folder") or obj:IsA("ServiceProvider") then return "[D]", C.amber end
	local ok, kids = pcall(function() return #obj:GetChildren() end)
	if ok and kids > 0 then return "[+]", C.text end
	return "[•]", C.muted
end

local function readSourceSafe(obj)
	local ok, src = pcall(function() return obj.Source end)
	if ok and type(src) == "string" then return src end
	return nil
end

local function lineCount(src)
	if not src or src == "" then return 0 end
	local _, n = src:gsub("\n", "")
	return n + 1
end

local function scriptState(obj)
	if obj:IsA("ModuleScript") then return "Module" end
	local okEn, en = pcall(function() return obj.Enabled end)
	if not okEn then
		local okDis, dis = pcall(function() return obj.Disabled end)
		en = okDis and (not dis) or nil
	end
	if en == false then return "ВЫКЛ" end
	return "ВКЛ"
end

local function safeFullName(obj)
	local ok, s = pcall(function() return obj:GetFullName() end)
	return ok and s or obj.Name
end

local function paginateLines(text, maxChars)
	if not text or text == "" then return {"(пусто)"} end
	local pages, buf, size = {}, {}, 0
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		if #line > maxChars then
			if #buf > 0 then
				pages[#pages + 1] = table.concat(buf, "\n")
				buf, size = {}, 0
			end
			local pos = 1
			while pos <= #line do
				local finish = math.min(#line, pos + maxChars - 1)
				if finish < #line then
					local okOff, nextStart = pcall(utf8.offset, line, 0, finish + 1)
					if okOff and nextStart and nextStart > pos then finish = nextStart - 1 end
				end
				pages[#pages + 1] = line:sub(pos, finish)
				pos = finish + 1
			end
		else
			if size + #line + 1 > maxChars and #buf > 0 then
				pages[#pages + 1] = table.concat(buf, "\n")
				buf, size = {}, 0
			end
			buf[#buf + 1] = line
			size = size + #line + 1
		end
	end
	if #buf > 0 then pages[#pages + 1] = table.concat(buf, "\n") end
	return #pages > 0 and pages or {"(пусто)"}
end

local function extractRequires(src)
	local list, seen = {}, {}
	if not src or #src > 400000 then return list end
	for req in src:gmatch("require%s*%(([^%)]+)%)") do
		local cleanReq = req:gsub("%s+", " "):sub(1, 70)
		if not seen[cleanReq] then
			seen[cleanReq] = true
			list[#list + 1] = cleanReq
		end
		if #list >= 30 then break end
	end
	return list
end

local function describeObject(obj)
	local lines = {
		"Имя:    " .. obj.Name,
		"Класс:  " .. obj.ClassName,
		"Путь:   " .. safeFullName(obj),
	}

	if isScript(obj) then
		lines[#lines + 1] = "Статус: " .. scriptState(obj)
		local okCtx, ctx = pcall(function() return obj.RunContext.Name end)
		if okCtx and type(ctx) == "string" then
			lines[#lines + 1] = "RunContext: " .. ctx
		end
		local src = readSourceSafe(obj)
		if src then
			lines[#lines + 1] = string.format("Размер: %d строк · %d байт", lineCount(src), #src)
			local reqs = extractRequires(src)
			lines[#lines + 1] = ""
			lines[#lines + 1] = "Зависимости require (" .. #reqs .. "):"
			if #reqs == 0 then
				lines[#lines + 1] = "  (не найдены)"
			else
				for _, r in ipairs(reqs) do lines[#lines + 1] = "  → " .. r end
			end
		else
			lines[#lines + 1] = "Код: недоступен для чтения"
		end
	elseif obj:IsA("ValueBase") then
		local ok, v = pcall(function() return obj.Value end)
		lines[#lines + 1] = "Значение: " .. (ok and tostring(v) or "(ошибка)")
	elseif obj:IsA("TextLabel") or obj:IsA("TextButton") then
		local ok, v = pcall(function() return obj.Text end)
		lines[#lines + 1] = "Текст: " .. (ok and tostring(v) or "")
	elseif obj:IsA("BasePart") then
		local p = obj.Position
		lines[#lines + 1] = string.format("Position: %.2f, %.2f, %.2f", p.X, p.Y, p.Z)
		lines[#lines + 1] = string.format("Size:     %.2f, %.2f, %.2f", obj.Size.X, obj.Size.Y, obj.Size.Z)
	elseif obj:IsA("Sound") then
		lines[#lines + 1] = "SoundId: " .. tostring(obj.SoundId)
	elseif obj:IsA("Decal") or obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
		local prop = obj:IsA("Decal") and "Texture" or "Image"
		lines[#lines + 1] = prop .. ": " .. tostring(obj[prop])
	end

	local okKids, kids = pcall(function() return obj:GetChildren() end)
	if okKids and #kids > 0 then
		local cntS, cntC, cntF = 0, 0, 0
		for _, ch in ipairs(kids) do
			if isScript(ch) then cntS += 1
			elseif isComm(ch) then cntC += 1
			elseif ch:IsA("Folder") then cntF += 1 end
		end
		lines[#lines + 1] = ""
		lines[#lines + 1] = string.format(
			"Прямых дочерних: %d  (папок: %d, скриптов: %d, связей: %d)",
			#kids, cntF, cntS, cntC
		)
	end

	local okAttr, attrs = pcall(function() return obj:GetAttributes() end)
	if okAttr and next(attrs) then
		lines[#lines + 1] = ""
		lines[#lines + 1] = "Атрибуты:"
		local keys = {}
		for k in pairs(attrs) do keys[#keys + 1] = k end
		table.sort(keys)
		for _, k in ipairs(keys) do
			lines[#lines + 1] = "  " .. k .. " = " .. tostring(attrs[k])
		end
	end

	local okTags, tags = pcall(function() return obj:GetTags() end)
	if okTags and #tags > 0 then
		table.sort(tags)
		lines[#lines + 1] = ""
		lines[#lines + 1] = "Теги: " .. table.concat(tags, ", ")
	end

	return table.concat(lines, "\n")
end

-- Построение интерфейса внутри DockWidgetPluginGui
local rootFrame = make("Frame", widget, {
	Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.bg, BorderSizePixel = 0,
})

-- Верхняя панель
local topBar = make("Frame", rootFrame, {
	Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, 0, 0, 42),
	BackgroundColor3 = C.panel, BorderSizePixel = 0,
})
stroke(topBar, C.line)
local btnBack = mkBtn(topBar, "←", UDim2.fromOffset(6, 7), UDim2.fromOffset(30, 28), C.card, C.text, 14)
local btnUp = mkBtn(topBar, "↑", UDim2.fromOffset(40, 7), UDim2.fromOffset(30, 28), C.card, C.text, 14)
local btnRefresh = mkBtn(topBar, "⟳", UDim2.fromOffset(74, 7), UDim2.fromOffset(30, 28), C.card, C.text, 14)

local pathBar = make("Frame", topBar, {
	Position = UDim2.fromOffset(112, 7), Size = UDim2.new(1, -460, 0, 28),
	BackgroundColor3 = C.bg, BorderSizePixel = 0,
})
corner(pathBar, 5)
stroke(pathBar, C.line)
local pathLabel = mkLabel(pathBar, "game / ReplicatedStorage", UDim2.fromOffset(8, 0), UDim2.new(1, -16, 1, 0), C.amber, 12, true)

local searchBox = make("TextBox", topBar, {
	Position = UDim2.new(1, -340, 0, 7), Size = UDim2.fromOffset(166, 28),
	BackgroundColor3 = C.bg, BorderSizePixel = 0, Text = "",
	PlaceholderText = "Поиск имени / кода…", PlaceholderColor3 = C.muted,
	TextColor3 = C.text, Font = Enum.Font.Gotham, TextSize = 12,
	ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
})
corner(searchBox, 5)
stroke(searchBox, C.line)
pad(searchBox, 8, 6, 0, 0)

local btnInCode = mkBtn(topBar, "В коде", UDim2.new(1, -168, 0, 7), UDim2.fromOffset(58, 28), C.card, C.muted, 11)
local btnGlobalSearch = mkBtn(topBar, "Везде", UDim2.new(1, -104, 0, 7), UDim2.fromOffset(62, 28), C.card, C.mint, 12)
local btnClearSearch = mkBtn(topBar, "×", UDim2.new(1, -36, 0, 7), UDim2.fromOffset(30, 28), C.card, C.text, 14)

-- Центральная область
local body = make("Frame", rootFrame, {
	Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 1, -70),
	BackgroundTransparency = 1,
})

-- Левый сайдбар
local sidebar = make("ScrollingFrame", body, {
	Position = UDim2.fromOffset(6, 6), Size = UDim2.new(0, 196, 1, -12),
	BackgroundColor3 = C.panel, BorderSizePixel = 0,
	CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 5,
})
corner(sidebar, 6)
stroke(sidebar, C.line)
pad(sidebar, 6, 6, 6, 6)
make("UIListLayout", sidebar, {Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder})

-- Список файлов (центр)
local listPanel = make("Frame", body, {
	Position = UDim2.fromOffset(208, 6), Size = UDim2.new(0.46, -108, 1, -12),
	BackgroundColor3 = C.panel, BorderSizePixel = 0,
})
corner(listPanel, 6)
stroke(listPanel, C.line)

local listHeader = make("Frame", listPanel, {
	Size = UDim2.new(1, 0, 0, 26), BackgroundColor3 = C.card, BorderSizePixel = 0,
})
corner(listHeader, 6)
mkLabel(listHeader, "ИМЯ", UDim2.fromOffset(10, 0), UDim2.new(0.65, 0, 1, 0), C.muted, 10, true)
mkLabel(listHeader, "ТИП / ИНФО", UDim2.new(0.65, 0, 0, 0), UDim2.new(0.35, -10, 1, 0), C.muted, 10, true, Enum.TextXAlignment.Right)

local listScroll = make("ScrollingFrame", listPanel, {
	Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 1, -60),
	BackgroundTransparency = 1, BorderSizePixel = 0,
	CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 6,
})
pad(listScroll, 4, 4, 4, 4)
make("UIListLayout", listScroll, {Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder})

local listFooter = make("Frame", listPanel, {
	Position = UDim2.new(0, 0, 1, -30), Size = UDim2.new(1, 0, 0, 30),
	BackgroundColor3 = C.card, BorderSizePixel = 0,
})
corner(listFooter, 6)
local btnListPrev = mkBtn(listFooter, "‹", UDim2.fromOffset(6, 4), UDim2.fromOffset(30, 22), C.panel, C.text, 13)
local listPageLbl = mkLabel(listFooter, "1 / 1", UDim2.fromOffset(40, 0), UDim2.new(1, -80, 1, 0), C.muted, 11, true, Enum.TextXAlignment.Center)
local btnListNext = mkBtn(listFooter, "›", UDim2.new(1, -36, 4, 0), UDim2.fromOffset(30, 22), C.panel, C.text, 13)
btnListNext.Position = UDim2.new(1, -36, 0, 4)

-- Правая панель (предпросмотр / свойства)
local prevPanel = make("Frame", body, {
	Position = UDim2.new(0.46, 106, 0, 6), Size = UDim2.new(0.54, -112, 1, -12),
	BackgroundColor3 = C.panel, BorderSizePixel = 0,
})
corner(prevPanel, 6)
stroke(prevPanel, C.line)

local prevTitle = mkLabel(prevPanel, "Выбери файл или папку", UDim2.fromOffset(10, 6), UDim2.new(1, -20, 0, 20), C.amber, 13, true)
local prevSub = mkLabel(prevPanel, "Двойной клик открывает папку или скрипт в редакторе Studio", UDim2.fromOffset(10, 25), UDim2.new(1, -20, 0, 16), C.muted, 11, false)

local actionRow = make("Frame", prevPanel, {
	Position = UDim2.fromOffset(8, 46), Size = UDim2.new(1, -16, 0, 26),
	BackgroundTransparency = 1,
})
local btnOpenEd = mkBtn(actionRow, "В редактор", UDim2.fromOffset(0, 0), UDim2.fromOffset(88, 24), C.card, C.mint, 11)
local btnEnter = mkBtn(actionRow, "Внутрь →", UDim2.fromOffset(92, 0), UDim2.fromOffset(74, 24), C.card, C.amber, 11)
local btnGoParent = mkBtn(actionRow, "В папку", UDim2.fromOffset(170, 0), UDim2.fromOffset(66, 24), C.card, C.text, 11)
local btnSelExp = mkBtn(actionRow, "В Explorer", UDim2.fromOffset(240, 0), UDim2.fromOffset(76, 24), C.card, C.blue, 11)
local btnCopySel = mkBtn(actionRow, "Выделить", UDim2.new(1, -72, 0, 0), UDim2.fromOffset(72, 24), C.card, C.text, 11)

local modeRow = make("Frame", prevPanel, {
	Position = UDim2.fromOffset(8, 76), Size = UDim2.new(1, -16, 0, 24),
	BackgroundTransparency = 1,
})
local btnTabInfo = mkBtn(modeRow, "Инфо", UDim2.fromOffset(0, 0), UDim2.fromOffset(68, 22), C.hover, C.text, 11)
local btnTabCode = mkBtn(modeRow, "Код", UDim2.fromOffset(72, 0), UDim2.fromOffset(68, 22), C.card, C.muted, 11)

local prevScroll = make("ScrollingFrame", prevPanel, {
	Position = UDim2.fromOffset(8, 104), Size = UDim2.new(1, -16, 1, -138),
	BackgroundColor3 = C.bg, BorderSizePixel = 0,
	CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
	ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 6,
})
corner(prevScroll, 5)
stroke(prevScroll, C.line)

local prevBox = make("TextBox", prevScroll, {
	Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, -10, 0, 180),
	AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
	TextColor3 = C.text, TextSize = 12, Font = Enum.Font.Code,
	TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
	TextWrapped = true, MultiLine = true, ClearTextOnFocus = false, Text = "",
})
pad(prevBox, 8, 8, 8, 8)

local prevFooter = make("Frame", prevPanel, {
	Position = UDim2.new(0, 0, 1, -30), Size = UDim2.new(1, 0, 0, 30),
	BackgroundColor3 = C.card, BorderSizePixel = 0,
})
corner(prevFooter, 6)
local btnCodePrev = mkBtn(prevFooter, "‹", UDim2.fromOffset(6, 4), UDim2.fromOffset(30, 22), C.panel, C.text, 13)
local codePageLbl = mkLabel(prevFooter, "1 / 1", UDim2.fromOffset(40, 0), UDim2.new(1, -80, 1, 0), C.muted, 11, true, Enum.TextXAlignment.Center)
local btnCodeNext = mkBtn(prevFooter, "›", UDim2.new(1, -36, 0, 4), UDim2.fromOffset(30, 22), C.panel, C.text, 13)

-- Нижняя строка состояния
local statusBar = make("Frame", rootFrame, {
	Position = UDim2.new(0, 0, 1, -28), Size = UDim2.new(1, 0, 0, 28),
	BackgroundColor3 = C.panel, BorderSizePixel = 0,
})
stroke(statusBar, C.line)
local statusLbl = mkLabel(statusBar, "Готово", UDim2.fromOffset(10, 0), UDim2.new(1, -20, 1, 0), C.muted, 11)

-- Состояние навигации
local LIST_PAGE_SIZE = 200
local CODE_PAGE_CHARS = 10000
local mode = "folder" -- "folder" | "scripts" | "comms" | "search"
local currentFolder = nil
local currentItems = {}
local filteredItems = {}
local listPage = 1
local history = {}
local selectedObj = nil
local previewTab = "info" -- "info" | "code"
local codePages = {""}
local codePage = 1
local searchInCode = false
local scanToken = 0
local lastClickObj, lastClickAt = nil, 0
local sidebarBtns = {}

local function setStatus(txt) statusLbl.Text = txt end

local function updateSidebarHighlight()
	for key, b in pairs(sidebarBtns) do
		local active = (mode == "scripts" and key == "__SCRIPTS__")
			or (mode == "comms" and key == "__COMMS__")
			or (mode == "folder" and currentFolder and currentFolder:GetFullName() == key)
		b.BackgroundColor3 = active and C.hover or C.card
		b.TextColor3 = active and C.amber or C.text
	end
end

local function updateCodeView()
	local total = #codePages
	codePage = math.clamp(codePage, 1, math.max(1, total))
	prevBox.Text = codePages[codePage] or ""
	prevScroll.CanvasPosition = Vector2.new(0, 0)
	codePageLbl.Text = codePage .. " / " .. math.max(1, total)
end

local function renderPreview()
	local isInfo = previewTab == "info"
	btnTabInfo.BackgroundColor3 = isInfo and C.hover or C.card
	btnTabInfo.TextColor3 = isInfo and C.text or C.muted
	btnTabCode.BackgroundColor3 = (not isInfo) and C.hover or C.card
	btnTabCode.TextColor3 = (not isInfo) and C.text or C.muted

	if not selectedObj then
		prevTitle.Text = "Выбери файл или папку"
		prevSub.Text = "Двойной клик: открыть папку или скрипт в редакторе"
		btnOpenEd.Visible, btnEnter.Visible, btnGoParent.Visible, btnSelExp.Visible = false, false, false, false
		codePages = {""}
		codePage = 1
		updateCodeView()
		return
	end

	local aliveObj = pcall(function() return selectedObj.Name end)
	if not aliveObj then
		selectedObj = nil
		renderPreview()
		return
	end

	local isScr = isScript(selectedObj)
	local okKids, kidsCount = pcall(function() return #selectedObj:GetChildren() end)
	kidsCount = okKids and kidsCount or 0

	prevTitle.Text = selectedObj.Name .. "   [" .. selectedObj.ClassName .. "]"
	prevSub.Text = safeFullName(selectedObj)
	btnOpenEd.Visible = isScr
	btnEnter.Visible = kidsCount > 0
	btnGoParent.Visible = selectedObj.Parent ~= nil and selectedObj.Parent ~= game
	btnSelExp.Visible = true
	btnTabCode.Visible = isScr

	if not isScr then previewTab = "info" end
	if previewTab == "code" and isScr then
		local src = readSourceSafe(selectedObj)
		if src then
			codePages = paginateLines(src, CODE_PAGE_CHARS)
		else
			codePages = {"(не удалось прочитать .Source)"}
		end
	else
		codePages = {describeObject(selectedObj)}
	end
	codePage = 1
	updateCodeView()
end

local function selectObject(obj, defaultCodeTab)
	selectedObj = obj
	if defaultCodeTab and isScript(obj) then
		previewTab = "code"
	else
		previewTab = "info"
	end
	renderPreview()
end

local function openInEditor(obj)
	if not isScript(obj) then return end
	task.spawn(function()
		local ok, err = pcall(function()
			return ScriptEditorService:OpenScriptDocumentAsync(obj)
		end)
		if ok then
			setStatus("Открыт в редакторе: " .. safeFullName(obj))
		else
			setStatus("Не удалось открыть: " .. tostring(err))
		end
	end)
end

local function sortObjects(list)
	table.sort(list, function(a, b)
		local function rank(x)
			if x:IsA("Folder") then return 1 end
			if isScript(x) then return 2 end
			if isComm(x) then return 3 end
			local ok, n = pcall(function() return #x:GetChildren() end)
			if ok and n > 0 then return 4 end
			return 5
		end
		local ra, rb = rank(a), rank(b)
		if ra ~= rb then return ra < rb end
		if a.Name ~= b.Name then return a.Name:lower() < b.Name:lower() end
		return safeFullName(a) < safeFullName(b)
	end)
end

local function renderList()
	for _, ch in ipairs(listScroll:GetChildren()) do
		if ch:IsA("GuiObject") then ch:Destroy() end
	end

	local total = #filteredItems
	local pages = math.max(1, math.ceil(total / LIST_PAGE_SIZE))
	listPage = math.clamp(listPage, 1, pages)
	listPageLbl.Text = string.format("%d / %d  (%d)", listPage, pages, total)

	local startIdx = (listPage - 1) * LIST_PAGE_SIZE + 1
	local endIdx = math.min(total, startIdx + LIST_PAGE_SIZE - 1)

	for i = startIdx, endIdx do
		local obj = filteredItems[i]
		local badge, badgeCol = getBadge(obj)
		local isSel = (obj == selectedObj)

		local row = make("TextButton", listScroll, {
			LayoutOrder = i, Size = UDim2.new(1, -4, 0, 26),
			BackgroundColor3 = isSel and C.hover or (i % 2 == 0 and C.bg or C.panel),
			BorderSizePixel = 0, Text = "", AutoButtonColor = true,
		})
		corner(row, 4)
		mkLabel(row, badge, UDim2.fromOffset(6, 0), UDim2.fromOffset(32, 26), badgeCol, 11, true)

		local nameText = obj.Name
		if mode ~= "folder" then
			local pName = obj.Parent and obj.Parent.Name or ""
			if pName ~= "" then nameText = obj.Name .. "   ·   " .. pName end
		end
		mkLabel(row, nameText, UDim2.fromOffset(40, 0), UDim2.new(0.68, -40, 1, 0), C.text, 12, false)

		local meta = obj.ClassName
		if isScript(obj) then
			local src = (mode == "folder") and readSourceSafe(obj) or nil
			local st = scriptState(obj)
			if src then
				meta = string.format("%d стр%s", lineCount(src), st == "ВЫКЛ" and " · ВЫКЛ" or "")
			else
				meta = obj.ClassName .. (st == "ВЫКЛ" and " · ВЫКЛ" or "")
			end
		elseif not isComm(obj) then
			local ok, kids = pcall(function() return #obj:GetChildren() end)
			if ok and kids > 0 then meta = kids .. " эл." end
		end
		mkLabel(row, meta, UDim2.new(0.68, 0, 0, 0), UDim2.new(0.32, -8, 1, 0), C.muted, 11, false, Enum.TextXAlignment.Right)

		track(row.Activated:Connect(function()
			local now = os.clock()
			if lastClickObj == obj and (now - lastClickAt) < 0.35 then
				lastClickObj, lastClickAt = nil, 0
				if isScript(obj) then
					openInEditor(obj)
				else
					local ok, kids = pcall(function() return #obj:GetChildren() end)
					if ok and kids > 0 then
						history[#history + 1] = {mode = mode, folder = currentFolder}
						mode = "folder"
						currentFolder = obj
						searchBox.Text = ""
						local okCh, chList = pcall(function() return obj:GetChildren() end)
						currentItems = okCh and chList or {}
						sortObjects(currentItems)
						filteredItems = currentItems
						listPage = 1
						pathLabel.Text = safeFullName(obj)
						updateSidebarHighlight()
						renderList()
						selectObject(obj)
					end
				end
			else
				lastClickObj, lastClickAt = obj, now
				selectObject(obj)
				renderList()
			end
		end))
	end
	listScroll.CanvasPosition = Vector2.new(0, 0)
end

local function applyLocalFilter()
	local q = searchBox.Text:lower():gsub("^%s+", ""):gsub("%s+$", "")
	if q == "" then
		filteredItems = currentItems
	else
		local out = {}
		for _, obj in ipairs(currentItems) do
			local hay = (obj.Name .. " " .. obj.ClassName .. " " .. safeFullName(obj)):lower()
			if hay:find(q, 1, true) then out[#out + 1] = obj end
		end
		filteredItems = out
	end
	listPage = 1
	renderList()
end

local function openFolder(folder, pushHist)
	if not folder then return end
	scanToken += 1
	if pushHist and (mode ~= "folder" or currentFolder ~= folder) then
		history[#history + 1] = {mode = mode, folder = currentFolder}
	end
	mode = "folder"
	currentFolder = folder
	local ok, kids = pcall(function() return folder:GetChildren() end)
	currentItems = ok and kids or {}
	sortObjects(currentItems)
	pathLabel.Text = safeFullName(folder)
	updateSidebarHighlight()
	applyLocalFilter()
	setStatus(string.format("Папка: %s  (%d эл.)", safeFullName(folder), #currentItems))
end

local function runVirtualScan(targetMode, query)
	scanToken += 1
	local myToken = scanToken
	if targetMode ~= "search" then
		history[#history + 1] = {mode = mode, folder = currentFolder}
	end
	mode = targetMode
	currentItems = {}
	filteredItems = {}
	listPage = 1
	local q = (query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")

	if targetMode == "scripts" then
		pathLabel.Text = "Весь плейс / Все скрипты и модули"
	elseif targetMode == "comms" then
		pathLabel.Text = "Весь плейс / Remote и Bindable"
	else
		pathLabel.Text = "Поиск везде: " .. q .. (searchInCode and " (и в коде)" or "")
	end
	updateSidebarHighlight()
	renderList()
	setStatus("Сканирование…")

	task.spawn(function()
		local results = {}
		local visited = 0
		for _, entry in ipairs(ROOTS) do
			if not entry.obj then continue end
			local stack = {entry.obj}
			while #stack > 0 do
				if myToken ~= scanToken then return end
				local cur = stack[#stack]
				stack[#stack] = nil
				visited += 1

				if cur ~= entry.obj then
					local match = false
					if targetMode == "scripts" then
						match = isScript(cur)
					elseif targetMode == "comms" then
						match = isComm(cur)
					elseif targetMode == "search" then
						local hay = (cur.Name .. " " .. cur.ClassName):lower()
						if hay:find(q, 1, true) then
							match = true
						elseif searchInCode and isScript(cur) then
							local src = readSourceSafe(cur)
							if src and src:lower():find(q, 1, true) then match = true end
						end
					end
					if match then
						results[#results + 1] = cur
						if #results >= 3000 and targetMode == "search" then break end
					end
				end

				local ok, kids = pcall(function() return cur:GetChildren() end)
				if ok then
					for i = #kids, 1, -1 do stack[#stack + 1] = kids[i] end
				end

				if visited % 300 == 0 then
					setStatus(string.format("Сканирование: проверено %d, найдено %d…", visited, #results))
					task.wait()
				end
			end
		end
		if myToken ~= scanToken then return end
		sortObjects(results)
		currentItems = results
		if targetMode == "search" then
			filteredItems = results
			renderList()
		else
			applyLocalFilter()
		end
		setStatus(string.format("Готово: проверено %d объектов, найдено %d", visited, #results))
	end)
end

-- Построение левой колонки
local function addSidebarItem(order, key, label, col, onClick)
	local b = mkBtn(sidebar, label, UDim2.new(), UDim2.new(1, -2, 0, 26), C.card, col or C.text, 12)
	b.LayoutOrder = order
	b.TextXAlignment = Enum.TextXAlignment.Left
	pad(b, 8, 6, 0, 0)
	sidebarBtns[key] = b
	track(b.Activated:Connect(onClick))
end

addSidebarItem(1, "__SCRIPTS__", "[S]  Все скрипты", C.purple, function()
	searchBox.Text = ""
	runVirtualScan("scripts")
end)
addSidebarItem(2, "__COMMS__", "[RE] Все связи", C.blue, function()
	searchBox.Text = ""
	runVirtualScan("comms")
end)

local sep = make("Frame", sidebar, {
	LayoutOrder = 3, Size = UDim2.new(1, -2, 0, 1),
	BackgroundColor3 = C.line, BorderSizePixel = 0,
})
for i, entry in ipairs(ROOTS) do
	if entry.obj then
		addSidebarItem(10 + i, entry.obj:GetFullName(), "[D]  " .. entry.label, C.text, function()
			searchBox.Text = ""
			openFolder(entry.obj, true)
		end)
	end
end

-- Привязка кнопок управления
track(btnBack.Activated:Connect(function()
	local prev = table.remove(history)
	if not prev then return end
	if prev.mode == "folder" and prev.folder then
		openFolder(prev.folder, false)
	elseif prev.mode == "scripts" then
		runVirtualScan("scripts")
	elseif prev.mode == "comms" then
		runVirtualScan("comms")
	end
end))
track(btnUp.Activated:Connect(function()
	if mode == "folder" and currentFolder and currentFolder.Parent and currentFolder.Parent ~= game then
		openFolder(currentFolder.Parent, true)
	end
end))
track(btnRefresh.Activated:Connect(function()
	if mode == "folder" and currentFolder then
		openFolder(currentFolder, false)
	elseif mode == "scripts" or mode == "comms" then
		runVirtualScan(mode)
	elseif mode == "search" and searchBox.Text ~= "" then
		runVirtualScan("search", searchBox.Text)
	end
end))
track(btnInCode.Activated:Connect(function()
	searchInCode = not searchInCode
	btnInCode.BackgroundColor3 = searchInCode and C.mint or C.card
	btnInCode.TextColor3 = searchInCode and C.bg or C.muted
end))
track(btnGlobalSearch.Activated:Connect(function()
	local q = searchBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
	if q == "" then
		setStatus("Введи текст для поиска по всему плейсу")
		return
	end
	runVirtualScan("search", q)
end))
track(btnClearSearch.Activated:Connect(function()
	searchBox.Text = ""
	if mode == "search" and currentFolder then
		openFolder(currentFolder, false)
	else
		applyLocalFilter()
	end
end))
track(searchBox:GetPropertyChangedSignal("Text"):Connect(function()
	if mode ~= "search" then applyLocalFilter() end
end))
track(searchBox.FocusLost:Connect(function(enterPressed)
	if enterPressed and mode == "search" and searchBox.Text ~= "" then
		runVirtualScan("search", searchBox.Text)
	end
end))
track(btnListPrev.Activated:Connect(function()
	listPage = math.max(1, listPage - 1)
	renderList()
end))
track(btnListNext.Activated:Connect(function()
	listPage += 1
	renderList()
end))
track(btnOpenEd.Activated:Connect(function()
	if selectedObj then openInEditor(selectedObj) end
end))
track(btnEnter.Activated:Connect(function()
	if selectedObj then openFolder(selectedObj, true) end
end))
track(btnGoParent.Activated:Connect(function()
	if selectedObj and selectedObj.Parent and selectedObj.Parent ~= game then
		openFolder(selectedObj.Parent, true)
		selectObject(selectedObj)
	end
end))
track(btnSelExp.Activated:Connect(function()
	if selectedObj then
		pcall(function() Selection:Set({selectedObj}) end)
		setStatus("Выделено в Explorer: " .. safeFullName(selectedObj))
	end
end))
track(btnCopySel.Activated:Connect(function()
	prevBox:CaptureFocus()
	task.defer(function()
		prevBox.CursorPosition = #prevBox.Text + 1
		prevBox.SelectionStart = 1
	end)
end))
track(btnTabInfo.Activated:Connect(function()
	previewTab = "info"
	renderPreview()
end))
track(btnTabCode.Activated:Connect(function()
	previewTab = "code"
	renderPreview()
end))
track(btnCodePrev.Activated:Connect(function()
	codePage -= 1
	updateCodeView()
end))
track(btnCodeNext.Activated:Connect(function()
	codePage += 1
	updateCodeView()
end))

-- Старт: открываем ReplicatedStorage или ServerScriptService
local startRoot = getSvc("ServerScriptService") or getSvc("ReplicatedStorage") or workspace
openFolder(startRoot, false)
