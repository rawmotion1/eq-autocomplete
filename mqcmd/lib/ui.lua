--[[
  The floating input box and its suggestion list (ImGui), drawn as one panel (the "command
  palette" look): the line, and below it while you type, the suggestions (two lines each, an icon
  for the kind) and a footer with the command's syntax and the keys.

  Keys while typing:
    Tab, or Right arrow at the end of the line   complete the word with the highlighted suggestion
    Up / Down                                    move through the suggestions; with none showing,
                                                 step through the lines you sent before
    Enter                                        send the line to MacroQuest (after Up/Down picked a
                                                 suggestion, that suggestion is taken first)
    Escape                                       clear the line (again: leave the box)
  The prompt icon at the left of the line moves the box; right-click it for options.
]]
local ImGui = require('ImGui')
local Icons = require('mq.Icons')
local Engine = require('mqcmd.lib.engine')

local M = {}
M.__index = M

local WINDOW = 'MQCmd###mqcmd'  -- ###: the window's id is only the part after it, so renaming never moves the box

---@param opts {engine:table, learn:table, sources:table, settings:table, saveSetting:fun(key:string), send:fun(line:string)}
function M.new(opts)
    local self = setmetatable({}, M)
    for k, v in pairs(opts) do self[k] = v end
    self.open = true
    self.away = false  -- set by init.lua while no character is in the world: the box isn't drawn
    self.text = ''
    self.cursor = 0
    self.prevCursor = 0
    self.result = { items = {}, token = { s = 1, e = 0 } }
    self.resultText, self.resultCursor, self.resultVersion = nil, nil, -1
    self.sel = 1
    self.picked = false  -- the highlight was moved with Up/Down: Enter takes that suggestion
    self.top = 1
    self.hist, self.histText = nil, nil
    self.focusNext = false
    self.pendingEdit = nil
    self.active = false
    self.hovered = false   -- the mouse is over the panel (keeps an open list open, to click in it)
    self.listOpen = false
    self.fitRows = nil     -- rows that fit on screen below the line
    self.centreNext = false  -- "Move to the center": put the box there on the next frame
    self.winX, self.winY, self.winW = nil, nil, nil  -- where the box was last drawn
    self.sent = nil        -- { line, at }: the line just sent, shown for a moment once the box hides
    self.callback = function(a, b) return self:onInput(b or a) end
    return self
end

-- -----------------------------------------------------------------------------------------
-- state

function M:rows()
    local rows = math.max(3, math.min(20, tonumber(self.settings.rows) or 8))
    return self.fitRows and math.min(rows, self.fitRows) or rows
end

function M:items()
    if self.hist then return {} end
    return self.result.items
end

function M:selected() return self:items()[self.sel] end

function M:refresh(force)
    local same = self.resultText == self.text and self.resultCursor == self.cursor
    -- fresh lists (spawns, names) only matter while you are typing; otherwise they'd keep being rebuilt
    if not force and same and (self.resultVersion == self.sources.version or not self.active) then
        return
    end
    local keep = (self.resultText == self.text) and self:selected()
    self.result = self.engine:suggest(self.text, self.cursor)
    self.resultText, self.resultCursor, self.resultVersion = self.text, self.cursor, self.sources.version
    self.sel = 1
    local kept = false
    if keep then
        for i, it in ipairs(self.result.items) do
            if it.w == keep.w then self.sel, kept = i, true; break end
        end
    end
    if not kept then self.picked = false end  -- a new list: nothing picked in it yet
    self:keepVisible()
end

function M:keepVisible()
    local n = #self:items()
    local rows = self:rows()
    if self.sel < self.top then self.top = self.sel end
    if self.sel > self.top + rows - 1 then self.top = self.sel - rows + 1 end
    self.top = math.max(1, math.min(self.top, math.max(1, n - rows + 1)))
end

function M:moveSel(delta)
    local n = #self:items()
    if n == 0 then return end
    self.sel = ((self.sel - 1 + delta) % n) + 1
    self.picked = true  -- Enter now takes this suggestion
    self:keepVisible()
end

-- replaces the whole text inside an InputText callback
local function setBuffer(data, text, cursor)
    data:DeleteChars(0, #data.Buffer)
    if text ~= '' then data:InsertChars(0, text) end
    data.CursorPos = cursor
    data.SelectionStart = cursor
    data.SelectionEnd = cursor
end

-- -----------------------------------------------------------------------------------------
-- keys (InputText callback: ImGui calls one of these per frame while the box has focus)

function M:accept(data)
    local text, cursor = data.Buffer, data.CursorPos
    local result, item
    if text == self.resultText and cursor == self.resultCursor then
        result, item = self.result, self:selected()
    else
        result = self.engine:suggest(text, cursor)
        item = result.items[1]
    end
    if not item then return false end
    local newText, newCursor = Engine.apply(text, result, item)
    setBuffer(data, newText, newCursor)
    self.cursor, self.prevCursor = newCursor, newCursor
    return true
end

function M:recall(data, up)
    local lines = self.learn:lines()
    if #lines == 0 then return end
    if up then
        self.hist = self.hist and math.max(1, self.hist - 1) or #lines
    else
        if not self.hist then return end
        self.hist = self.hist + 1
        if self.hist > #lines then
            self.hist, self.histText = nil, nil
            setBuffer(data, '', 0)
            return
        end
    end
    local line = lines[self.hist]
    self.histText = line
    setBuffer(data, line, #line)
end

function M:onInput(data)
    local flag = data.EventFlag
    if flag == ImGuiInputTextFlags.CallbackAlways then
        if self.pendingEdit then
            setBuffer(data, self.pendingEdit.text, self.pendingEdit.cursor)
            self.pendingEdit = nil
        end
        local len = #data.Buffer
        -- Right arrow completes only when the cursor was already at the end of the line
        if ImGui.IsKeyPressed(ImGuiKey.RightArrow) and self.prevCursor == len and data.CursorPos == len
            and not data:HasSelection() then
            self:accept(data)
        end
        self.cursor = data.CursorPos
        self.prevCursor = data.CursorPos
    elseif flag == ImGuiInputTextFlags.CallbackCompletion then
        self:accept(data)
    elseif flag == ImGuiInputTextFlags.CallbackHistory then
        local up = data.EventKey == ImGuiKey.UpArrow
        if #self:items() > 0 then
            self:moveSel(up and -1 or 1)
        else
            self:recall(data, up)
        end
    end
    return 0
end

-- -----------------------------------------------------------------------------------------
-- drawing

---Sends `line` (trimmed, with a "/" in front if it has none) and learns from it. Returns the line
---sent, or nil for an empty one.
---@return string|nil
function M:submit(line)
    line = line:gsub('^%s+', ''):gsub('%s+$', '')
    if line == '' then return nil end
    if line:sub(1, 1) ~= "/" then line = "/" .. line end
    self.engine:record(line)
    self.send(line)
    return line
end

-- MacroQuest's ImGui binding returns some positions and sizes as two numbers and some as one
-- ImVec2: GetMouseDragDelta gives an ImVec2 in game (2026-11-23) although mq-definitions says
-- two numbers. Everything read here goes through xy() so either form works.
local function xy(a, b)
    if type(a) == 'number' then return a, (type(b) == 'number' and b or 0) end
    if a ~= nil then return a.x or 0, a.y or 0 end
    return 0, 0
end

-- Is any keyboard key held (ImGuiKey.Tab .. KeypadEqual are the keyboard's keys)? Once the box has
-- the cursor, MacroQuest stops passing keys to EverQuest, so a key still held then (the one that
-- opened the box) is never seen released by EverQuest, which then ignores its next press.
local function keysHeld()
    for key = ImGuiKey.Tab, ImGuiKey.KeypadEqual do
        if ImGui.IsKeyDown(key) then return true end
    end
    return false
end

-- colours, as 0..1 RGBA
local C = {
    panel = { 0.106, 0.122, 0.153, 0.97 },
    border = { 0.169, 0.192, 0.251, 1 },
    field = { 0.137, 0.161, 0.216, 1 },
    text = { 0.902, 0.910, 0.933, 1 },
    syntax = { 0.788, 0.816, 0.871, 1 },
    muted = { 0.639, 0.671, 0.745, 1 },
    ghost = { 0.490, 0.522, 0.600, 1 },
    selected = { 0.149, 0.188, 0.267, 1 },
    hover = { 0.133, 0.157, 0.220, 1 },
    keycap = { 0.227, 0.267, 0.349, 1 },
    accent = { 0.369, 0.918, 0.831, 1 },
    none = { 0, 0, 0, 0 },
}
-- an icon's colour, and the tint of the square behind it
local TINT = {
    mint = { { 0.369, 0.918, 0.831, 1 }, { 0.078, 0.227, 0.212, 1 } },
    amber = { { 0.961, 0.702, 0.373, 1 }, { 0.227, 0.165, 0.078, 1 } },
    lilac = { { 0.769, 0.698, 0.984, 1 }, { 0.173, 0.141, 0.282, 1 } },
    blue = { { 0.541, 0.706, 1.000, 1 }, { 0.118, 0.165, 0.267, 1 } },
    rose = { { 0.976, 0.659, 0.831, 1 }, { 0.231, 0.114, 0.184, 1 } },
    slate = { { 0.639, 0.671, 0.745, 1 }, { 0.165, 0.188, 0.251, 1 } },
}
-- each kind of suggestion: icon (MacroQuest's icon font), tint
local KIND = {
    command = { Icons.FA_TERMINAL, 'blue' }, alias = { Icons.FA_LINK, 'blue' }, aliases = { Icons.FA_LINK, 'blue' },
    keyword = { Icons.FA_TAG, 'slate' }, learned = { Icons.FA_HISTORY, 'slate' }, plugins = { Icons.FA_PLUG, 'slate' },
    names = { Icons.FA_USER, 'mint' }, dngroups = { Icons.FA_USERS, 'lilac' },
    spawns = { Icons.FA_CROSSHAIRS, 'amber' }, zones = { Icons.FA_MAP_MARKER, 'amber' }, items = { Icons.FA_CUBE, 'amber' },
    spells = { Icons.FA_MAGIC, 'rose' }, abilities = { Icons.FA_BOLT, 'rose' }, discs = { Icons.FA_BOLT, 'rose' },
    buffs = { Icons.FA_HEART, 'rose' },
    scripts = { Icons.FA_FILE_CODE_O, 'blue' }, running = { Icons.FA_PLAY, 'blue' }, macros = { Icons.FA_FILE_O, 'blue' },
}

local function col(c) return ImGui.GetColorU32(c[1], c[2], c[3], c[4]) end

local function kindOf(item)
    if item.kind == 'names' and (item.d == 'group' or item.d == 'raid') then return KIND.dngroups end
    return KIND[item.kind] or KIND.keyword
end

-- sizes, all from the font size, so the panel scales with it
local function metrics()
    local fs = ImGui.GetFontSize()
    local function r(f) return math.floor(fs * f + 0.5) end
    local m = { fs = fs, pad = r(0.85), field = r(2.6), gap = r(0.7), rowPadX = r(0.7), rowPadY = r(0.4),
        lineGap = r(0.2), icon = r(2), capH = r(1.4), capPadX = r(0.35), capRound = r(0.3), round = r(0.85),
        smallRound = r(0.55), rowGap = math.max(1, r(0.15)) }
    m.row = fs * 2 + m.lineGap + m.rowPadY * 2   -- two lines of text
    m.footer = m.capH
    return m
end

-- `text` cut to `maxW` pixels, ending in "..." when it doesn't fit
local function fit(text, maxW)
    if maxW <= 0 then return '' end
    if (xy(ImGui.CalcTextSize(text))) <= maxW then return text end
    local lo, hi = 0, #text
    while lo < hi do
        local mid = math.floor((lo + hi + 1) / 2)
        if (xy(ImGui.CalcTextSize(text:sub(1, mid) .. '...'))) <= maxW then lo = mid else hi = mid - 1 end
    end
    return text:sub(1, lo) .. '...'
end

local function capWidth(label, m) return (xy(ImGui.CalcTextSize(label))) + m.capPadX * 2 end

-- a key drawn as a keycap with its top left at x, y; returns its width
local function keycap(dl, x, y, label, m)
    local w = capWidth(label, m)
    dl:AddRectFilled(ImVec2(x, y), ImVec2(x + w, y + m.capH), col(C.panel), m.capRound)
    dl:AddRect(ImVec2(x, y), ImVec2(x + w, y + m.capH), col(C.keycap), m.capRound)
    dl:AddText(ImVec2(x + m.capPadX, y + (m.capH - m.fs) / 2), col(C.text), label)
    return w
end

-- the prompt icon at the left of the line: drag it to move the box, right-click it for options
function M:grip(x, y, m)
    ImGui.SetCursorScreenPos(x, y)
    ImGui.InvisibleButton('##mqcmd_grip', m.field, m.field)
    if ImGui.IsItemActive() and ImGui.IsMouseDragging(ImGuiMouseButton.Left) and not self.settings.locked then
        local dx, dy = xy(ImGui.GetMouseDragDelta(ImGuiMouseButton.Left))
        local x, y = xy(ImGui.GetWindowPos())
        ImGui.SetWindowPos(x + dx, y + dy)
        ImGui.ResetMouseDragDelta(ImGuiMouseButton.Left)
    end
    if ImGui.IsItemHovered() and not ImGui.IsItemActive() then
        ImGui.SetTooltip(self.settings.locked and 'Locked. Right-click for options.' or 'Drag to move. Right-click for options.')
    end
    if ImGui.BeginPopupContextItem('##mqcmd_menu') then
        local s = self.settings
        local function set(key, value)
            if s[key] == value then return end
            s[key] = value
            self.saveSetting(key)
        end
        local _, v
        _, v = ImGui.MenuItem('Keep focus after Enter', nil, s.keepFocus); set('keepFocus', v)
        _, v = ImGui.MenuItem('Hide after sending', nil, s.hideOnSend); set('hideOnSend', v)
        _, v = ImGui.MenuItem('Show what was sent', nil, s.showSent, s.hideOnSend); set('showSent', v)
        _, v = ImGui.MenuItem('Show command syntax', nil, s.showSyntax); set('showSyntax', v)
        _, v = ImGui.MenuItem('Lock position and size', nil, s.locked); set('locked', v)
        if ImGui.BeginMenu('Rows in the list') then
            for _, n in ipairs({ 5, 8, 12, 16 }) do
                if ImGui.MenuItem(tostring(n), nil, s.rows == n) then set('rows', n) end
            end
            ImGui.EndMenu()
        end
        ImGui.Separator()
        if ImGui.MenuItem('Move to the center') then self.centreNext = true end
        if ImGui.MenuItem('Hide (/mqcmd to show)') then self.open = false end
        ImGui.EndPopup()
    end
    local icon = Icons.FA_TERMINAL
    local iw, ih = xy(ImGui.CalcTextSize(icon))
    ImGui.GetWindowDrawList():AddText(ImVec2(x + (m.field - iw) / 2, y + (m.field - ih) / 2), col(C.accent), icon)
end

-- grey preview of the highlighted suggestion after the cursor (padX, padY: the line's padding)
local function ghost(self, minX, minY, maxX, padX, padY)
    local item = self:selected()
    if not item or not self.active then return end
    local rest = Engine.ghost(self.text, self.cursor, self.result, item)
    if not rest then return end
    local typedW = (xy(ImGui.CalcTextSize(self.text)))
    local restW = (xy(ImGui.CalcTextSize(rest)))
    local x = minX + padX + typedW
    if x + restW > maxX - padX then return end  -- the line has scrolled or is too narrow
    ImGui.GetWindowDrawList():AddText(ImVec2(x, minY + padY), col(C.ghost), rest)
end

local KIND_LABEL = {
    command = '', keyword = '', names = 'character', spawns = 'spawn', spells = 'spell', items = 'item',
    abilities = 'ability', discs = 'disc', buffs = 'buff', scripts = 'script', running = 'running',
    macros = 'macro', plugins = 'plugin', dngroups = 'group', aliases = 'alias', alias = '', learned = '',
    zones = 'zone',
}

local function describe(item)
    local d = item.d or KIND_LABEL[item.kind] or ''
    if d == '' and item.kind == 'keyword' then d = 'keyword' end
    if item.uses and item.uses > 0 then
        d = (d ~= '' and d ~= 'used before') and (d .. '  (' .. item.uses .. 'x)') or ('used ' .. item.uses .. 'x')
    end
    return d
end

-- one suggestion: a tinted square with the kind's icon, the name, and its description under it;
-- the highlighted one also shows the Tab key. Clicking it completes the word. One that is there
-- only because it was typed also gets an x at the end, a separate button that forgets it (the
-- line's own button stops before it, so clicking the x never takes the suggestion). Returns
-- whether the x was clicked.
function M:drawRow(dl, item, i, x, y, w, m)
    local xw = item.forget and m.capH or 0                   -- the x's square
    local xLeft = x + w - m.rowPadX - xw
    ImGui.SetCursorScreenPos(x, y)
    if ImGui.InvisibleButton('##mqcmd_item' .. i, item.forget and (xLeft - m.capPadX - x) or w, m.row) then
        self.sel = i
        local text, cursor = Engine.apply(self.text, self.result, item)
        self.text, self.cursor = text, cursor
        self.pendingEdit = { text = text, cursor = cursor }
        self.focusNext = true
    end
    local rowHovered = ImGui.IsItemHovered()
    local forgetClicked, forgetHovered = false, false
    if item.forget then
        local xTop = y + (m.row - xw) / 2
        ImGui.SetCursorScreenPos(xLeft, xTop)
        forgetClicked = ImGui.InvisibleButton('##mqcmd_forget' .. i, xw, xw)
        forgetHovered = ImGui.IsItemHovered()
        if forgetHovered then ImGui.SetTooltip('Forget this (typed by mistake?)') end
    end
    local selected = i == self.sel
    if selected or rowHovered or forgetHovered then
        dl:AddRectFilled(ImVec2(x, y), ImVec2(x + w, y + m.row), col(selected and C.selected or C.hover), m.smallRound)
    end
    local kind = kindOf(item)
    local tint = TINT[kind[2]]
    local ix, iy = x + m.rowPadX, y + (m.row - m.icon) / 2
    dl:AddRectFilled(ImVec2(ix, iy), ImVec2(ix + m.icon, iy + m.icon), col(tint[2]), m.smallRound)
    local gw, gh = xy(ImGui.CalcTextSize(kind[1]))
    dl:AddText(ImVec2(ix + (m.icon - gw) / 2, iy + (m.icon - gh) / 2), col(tint[1]), kind[1])
    local tx = ix + m.icon + m.rowPadX
    local right = x + w - m.rowPadX
    if item.forget then
        local xTop = y + (m.row - xw) / 2
        if forgetHovered then
            dl:AddRectFilled(ImVec2(xLeft, xTop), ImVec2(xLeft + xw, xTop + xw), col(C.keycap), m.capRound)
        end
        local glyph = Icons.FA_TIMES
        local cw, ch = xy(ImGui.CalcTextSize(glyph))
        dl:AddText(ImVec2(xLeft + (xw - cw) / 2, xTop + (xw - ch) / 2), col(forgetHovered and C.text or C.muted), glyph)
        right = xLeft - m.capPadX * 2
    end
    if selected then
        right = right - capWidth('Tab', m)
        keycap(dl, right, y + (m.row - m.capH) / 2, 'Tab', m)
        right = right - m.rowPadX
    end
    dl:AddText(ImVec2(tx, y + m.rowPadY), col(C.text), fit(item.w, right - tx))
    local d = describe(item)
    if d ~= '' then dl:AddText(ImVec2(tx, y + m.rowPadY + m.fs + m.lineGap), col(C.muted), fit(d, right - tx)) end
    return forgetClicked
end

local HINTS = { { 'Tab', 'complete' }, { 'Up Down', 'choose' }, { 'Enter', 'run' } }

-- the footer: the command's syntax on the left; on the right, where the list is longer than the
-- rows shown, which ones they are, and the keys (as many as fit, Tab first)
function M:drawFooter(dl, x, y, w, m, items, n, syntax)
    local ty = y + (m.footer - m.fs) / 2
    local left = syntax and ((self.result.outer and (self.result.outer .. ' > ') or '') .. syntax) or ''
    local count = #items > n and string.format('%d-%d of %d', self.top, math.min(#items, self.top + n - 1), #items) or nil
    local function hintW(h) return capWidth(h[1], m) + m.capPadX + (xy(ImGui.CalcTextSize(h[2]))) end
    local hints, rightW = {}, count and (xy(ImGui.CalcTextSize(count))) or 0
    local leftW = left ~= '' and (xy(ImGui.CalcTextSize(left))) + m.gap or 0
    for _, h in ipairs(HINTS) do
        local add = hintW(h) + ((rightW > 0) and m.gap or 0)
        if leftW + rightW + add > w then break end
        hints[#hints + 1] = h
        rightW = rightW + add
    end
    if left ~= '' then dl:AddText(ImVec2(x, ty), col(C.syntax), fit(left, w - rightW - m.gap)) end
    local rx = x + w - rightW
    if count then
        dl:AddText(ImVec2(rx, ty), col(C.muted), count)
        rx = rx + (xy(ImGui.CalcTextSize(count))) + m.gap
    end
    for _, h in ipairs(hints) do
        rx = rx + keycap(dl, rx, y, h[1], m) + m.capPadX
        dl:AddText(ImVec2(rx, ty), col(C.muted), h[2])
        rx = rx + (xy(ImGui.CalcTextSize(h[2]))) + m.gap
    end
end

---Prints a drawing error to the MQ console once (not every frame).
function M:report(err)
    err = tostring(err)
    if err ~= self.lastError then
        self.lastError = err
        print('\ar[mqcmd]\ax UI error (the box keeps running): ' .. err)
    end
end

local SENT_FOR = 1.2  -- seconds the "Sent" confirmation shows; it fades in and out

-- After Enter hides the box: what was sent, where the line was, fading out. A window of its own
-- that takes no clicks or focus (so the key still opens the box with one press); the box opening
-- again drops it.
function M:drawSent()
    local s = self.sent
    if not s or self.open or self.away then return end
    local age = ImGui.GetTime() - s.at
    if age >= SENT_FOR then
        self.sent = nil
        return
    end
    local m = metrics()
    local display = ImGui.GetIO().DisplaySize
    local cx = self.winX and (self.winX + (self.winW or 0) / 2) or display.x / 2
    ImGui.SetNextWindowPos(cx, (self.winY or display.y / 2) + m.pad, ImGuiCond.Always, 0.5, 0)
    local flags = bit32.bor(ImGuiWindowFlags.NoTitleBar, ImGuiWindowFlags.NoResize, ImGuiWindowFlags.NoMove,
        ImGuiWindowFlags.NoScrollbar, ImGuiWindowFlags.NoCollapse, ImGuiWindowFlags.AlwaysAutoResize,
        ImGuiWindowFlags.NoSavedSettings, ImGuiWindowFlags.NoFocusOnAppearing, ImGuiWindowFlags.NoInputs,
        ImGuiWindowFlags.NoDocking)
    -- Alpha stays pushed until End: the window and what is drawn in it fade together
    ImGui.PushStyleVar(ImGuiStyleVar.Alpha, math.max(0, math.min(1, age / 0.12, (SENT_FOR - age) / 0.3)))
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, m.rowPadX, m.rowPadY)
    ImGui.PushStyleVar(ImGuiStyleVar.WindowRounding, m.smallRound)
    ImGui.PushStyleVar(ImGuiStyleVar.WindowBorderSize, 1)
    ImGui.PushStyleColor(ImGuiCol.WindowBg, C.panel[1], C.panel[2], C.panel[3], C.panel[4])
    ImGui.PushStyleColor(ImGuiCol.Border, C.border[1], C.border[2], C.border[3], C.border[4])
    local _, show = ImGui.Begin('##mqcmd_sent', nil, flags)
    ImGui.PopStyleColor(2)
    ImGui.PopStyleVar(3)
    if show then
        local ok, err = pcall(function()
            -- a tinted square with a tick, "Sent", and the line (cut to the box's width)
            local sq = math.floor(m.fs * 1.5 + 0.5)
            local label = 'Sent'
            local lw = (xy(ImGui.CalcTextSize(label)))
            local line = fit(s.line, (self.winW or m.fs * 40) - m.rowPadX * 2 - sq - lw - m.gap * 2)
            local x, y = xy(ImGui.GetCursorScreenPos())
            local dl = ImGui.GetWindowDrawList()
            local tint = TINT.mint
            dl:AddRectFilled(ImVec2(x, y), ImVec2(x + sq, y + sq), col(tint[2]), m.smallRound)
            local gw, gh = xy(ImGui.CalcTextSize(Icons.FA_CHECK))
            dl:AddText(ImVec2(x + (sq - gw) / 2, y + (sq - gh) / 2), col(tint[1]), Icons.FA_CHECK)
            local ty = y + (sq - m.fs) / 2
            dl:AddText(ImVec2(x + sq + m.gap, ty), col(C.accent), label)
            dl:AddText(ImVec2(x + sq + m.gap + lw + m.gap, ty), col(C.text), line)
            ImGui.Dummy(sq + m.gap + lw + m.gap + (xy(ImGui.CalcTextSize(line))), sq)
        end)
        if not ok then self:report(err) end
    end
    ImGui.End()
    ImGui.PopStyleVar()  -- Alpha
end

function M:draw()
    self:drawSent()
    if not self.open or self.away then return end
    self:refresh()  -- here, so the panel's height below fits this frame's list
    local m = metrics()
    local display = ImGui.GetIO().DisplaySize
    local items = self:items()
    local syntax = self.settings.showSyntax and self.result.cmd and self.result.cmd.s and self.result.cmd.s[1] or nil
    -- the list shows while you type, and stays while the mouse is over the panel (to click in it)
    local showList = (self.active or (self.listOpen and self.hovered)) and not self.hist
        and (#items > 0 or syntax ~= nil)
    self.listOpen = showList
    -- as many rows as fit on screen below the line
    local below = display.y - (self.winY or 0) - m.pad * 2 - m.field - m.gap * 3 - 1 - m.footer
    self.fitRows = math.max(1, math.floor((below + m.rowGap) / (m.row + m.rowGap)))
    local n = showList and math.min(#items, self:rows()) or 0
    local h = m.pad * 2 + m.field
    if showList then
        h = h + m.gap + (n > 0 and (n * m.row + (n - 1) * m.rowGap + m.gap) or 0) + 1 + m.gap + m.footer
    end
    ImGui.SetNextWindowSize(m.fs * 40, h, ImGuiCond.FirstUseEver)
    -- the first time (and on "Move to the center"): the line in the very centre of the screen, like
    -- a command palette; the list then opens downward from it
    local centreY = display.y / 2 - (m.pad * 2 + m.field) / 2
    ImGui.SetNextWindowPos(display.x / 2, centreY, self.centreNext and ImGuiCond.Always or ImGuiCond.FirstUseEver, 0.5, 0)
    self.centreNext = false
    ImGui.SetNextWindowSizeConstraints(m.fs * 16, h, display.x, h)
    local flags = bit32.bor(ImGuiWindowFlags.NoTitleBar, ImGuiWindowFlags.NoScrollbar,
        ImGuiWindowFlags.NoScrollWithMouse, ImGuiWindowFlags.NoCollapse, ImGuiWindowFlags.NoDocking)
    if self.settings.locked then flags = bit32.bor(flags, ImGuiWindowFlags.NoMove, ImGuiWindowFlags.NoResize) end
    -- ImGui puts the cursor in a text field only in the focused window: focus the window first,
    -- or the first press of the key (EverQuest having focus) does nothing visible
    if self.focusNext then ImGui.SetNextWindowFocus() end
    -- the panel's look; taken back right after Begin, so the options menu keeps the usual one
    ImGui.PushStyleVar(ImGuiStyleVar.WindowPadding, m.pad, m.pad)
    ImGui.PushStyleVar(ImGuiStyleVar.WindowRounding, m.round)
    ImGui.PushStyleVar(ImGuiStyleVar.WindowBorderSize, 1)
    ImGui.PushStyleColor(ImGuiCol.WindowBg, C.panel[1], C.panel[2], C.panel[3], C.panel[4])
    ImGui.PushStyleColor(ImGuiCol.Border, C.border[1], C.border[2], C.border[3], C.border[4])
    local _, show = ImGui.Begin(WINDOW, nil, flags)
    ImGui.PopStyleColor(2)
    ImGui.PopStyleVar(3)
    if show then
        -- an error between Begin and End would leave End uncalled, which pauses all of ImGui
        local ok, err = pcall(self.drawBox, self, m, items, n, showList, syntax)
        if not ok then self:report(err) end
        -- AllowWhenBlockedByActiveItem: while the mouse button is down on a suggestion, that button
        -- is the active item, and plain IsWindowHovered() says no; the list then closed before the
        -- button was released, so a click never landed
        self.hovered = ImGui.IsWindowHovered(ImGuiHoveredFlags.AllowWhenBlockedByActiveItem)
        self.winX, self.winY = xy(ImGui.GetWindowPos())
        self.winW = (xy(ImGui.GetWindowSize()))
    else
        self.hovered = false
    end
    ImGui.End()
end

function M:drawBox(m, items, n, showList, syntax)
    local minX, minY, maxX
    local dl = ImGui.GetWindowDrawList()
    local x0, y0 = xy(ImGui.GetCursorScreenPos())
    local w = (xy(ImGui.GetContentRegionAvail()))
    do
        -- the line: a rounded field holding the prompt icon (the grip) and the text
        dl:AddRectFilled(ImVec2(x0, y0), ImVec2(x0 + w, y0 + m.field), col(C.field), m.smallRound)
        self:grip(x0, y0, m)
        ImGui.SetCursorScreenPos(x0 + m.field, y0)
        ImGui.SetNextItemWidth(w - m.field)
        if self.focusNext then
            -- take the cursor once every key is let go (or after 1.5 s of a key held)
            self.focusWaitSince = self.focusWaitSince or ImGui.GetTime()
            if not keysHeld() or ImGui.GetTime() - self.focusWaitSince > 1.5 then
                ImGui.SetKeyboardFocusHere()
                self.focusNext, self.focusWaitSince = false, nil
            end
        end
        local inputFlags = bit32.bor(ImGuiInputTextFlags.EnterReturnsTrue, ImGuiInputTextFlags.CallbackCompletion,
            ImGuiInputTextFlags.CallbackHistory, ImGuiInputTextFlags.CallbackAlways, ImGuiInputTextFlags.EscapeClearsAll)
        -- the text sits on the field drawn above: no frame of its own, as tall as the field. The
        -- style is pushed for this one call, in pcall so it is always taken back
        local padX, padY = math.floor(m.fs * 0.15 + 0.5), (m.field - m.fs) / 2
        ImGui.PushStyleVar(ImGuiStyleVar.FramePadding, padX, padY)
        for _, idx in ipairs({ ImGuiCol.FrameBg, ImGuiCol.FrameBgHovered, ImGuiCol.FrameBgActive }) do
            ImGui.PushStyleColor(idx, 0, 0, 0, 0)
        end
        local okInput, text, entered = pcall(ImGui.InputTextWithHint, '##mqcmd_input', '/command   (Tab completes)',
            self.text, inputFlags, self.callback)
        ImGui.PopStyleColor(3)
        ImGui.PopStyleVar()
        if not okInput then error(text, 0) end
        self.active = ImGui.IsItemActive()
        -- left with Escape or Enter: the box's window would keep ImGui's focus, and the next press of
        -- the key would do nothing; let go of it, as clicking in EverQuest does
        local leftByKey = ImGui.IsItemDeactivated() and (entered or ImGui.IsKeyPressed(ImGuiKey.Escape))
        minX, minY = xy(ImGui.GetItemRectMin())
        maxX = (xy(ImGui.GetItemRectMax()))

        if text ~= self.text then
            self.text = text or ''
            if self.cursor > #self.text then self.cursor = #self.text end
            if self.hist and self.text ~= self.histText then self.hist, self.histText = nil, nil end
        end
        if entered then
            local line = self.text
            -- a suggestion picked with Up/Down is taken first; otherwise the line is sent as typed
            local item = self.picked and self.resultText == line and self:selected()
            if item then line = Engine.apply(line, self.result, item, true) end
            self.picked = false
            self.text, self.cursor, self.prevCursor = '', 0, 0
            self.hist, self.histText = nil, nil
            local sent = self:submit(line)
            -- hide the box once the line is sent (the key or /mqcmd show brings it back), saying
            -- for a moment what was sent; or keep the cursor in it for the next line
            if self.settings.hideOnSend then
                self.open = false
                if sent and self.settings.showSent then self.sent = { line = sent, at = ImGui.GetTime() } end
            elseif self.settings.keepFocus then
                self.focusNext = true
            end
        end
        if leftByKey and not self.focusNext then ImGui.SetWindowFocus(nil) end  -- nil: no window
        ghost(self, minX, minY, maxX, padX, padY)
    end
    if showList then
        -- the suggestions, then a line, then the footer
        local y = y0 + m.field + m.gap
        local forgotten = nil
        for i = self.top, math.min(#items, self.top + n - 1) do
            if self:drawRow(dl, items[i], i, x0, y, w, m) then forgotten = items[i] end
            y = y + m.row + m.rowGap
        end
        if forgotten then
            -- after the list is drawn: the suggestions are worked out again without it, and the
            -- cursor goes back to the line as it was
            self.engine:forget(forgotten)
            self:refresh(true)
            self.pendingEdit = { text = self.text, cursor = self.cursor }
            self.focusNext = true
        end
        if n > 0 then y = y - m.rowGap + m.gap end
        dl:AddLine(ImVec2(x0, y), ImVec2(x0 + w, y), col(C.border))
        self:drawFooter(dl, x0, y + 1 + m.gap, w, m, items, n, syntax)
    end
end

---Empties the line and the Up/Down recall: another character is now playing in this window.
function M:reset()
    self.text, self.cursor, self.prevCursor = '', 0, 0
    self.hist, self.histText = nil, nil
    self.pendingEdit = nil
    self.picked = false
    self.sent = nil
    self.resultText = nil  -- suggestions are worked out again
end

---Shows the box and puts the cursor in it. With `line`, starts a fresh line holding it
---(the "/" key passes "/", like EverQuest's chat box).
---@param line? string
function M:focus(line)
    self.open = true
    self.focusNext = true
    self.sent = nil
    if line and not self.active then  -- never wipe a line you are typing
        self.text, self.cursor, self.prevCursor = line, #line, #line
        self.hist, self.histText = nil, nil
        self.pendingEdit = { text = line, cursor = #line }
    end
end

return M
