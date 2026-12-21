--- @sync entry
-- superfile (spf) look and keys for yazi.
--
--   ╭ sidebar ─╮╭ file panel ─────────────╮  preview (no border)
--   │ places   ││ path                    │
--   │ Pinned ──│├─────────────────────────┤
--   │ Disks ───││ (/) Type something      │
--   │          ││ › file                  │
--   ╰──────────╯╰──────┤ Name ├┤ Browser ├╯
--   ╭ Processes ╮╭ Metadata ╮╭ Clipboard ╮
--
-- Colors come from the yazi theme, which follows the Omarchy theme.
-- Keys: yazi defaults, plus spf arrows from ~/.config/yazi/keymap.toml (gs: sidebar, gp: pin).
-- sidebar can take them when it has focus, like spf's `s`).

local M = {}

local H, V = ui.Layout.HORIZONTAL, ui.Layout.VERTICAL
local SIDEBAR_WIDTH = 20 -- like spf's sidebar_width, borders not included
local BOTTOM_HEIGHT = 11 -- bottom panel row, borders included
local MIN_ROWS_FOR_BOTTOM = 26 -- hide the bottom row on short terminals
local MIN_COLS_FOR_SIDEBAR = 90 -- hide the sidebar on narrow terminals

local HOME = os.getenv("HOME") or "/"
local PIN_FILE = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/yazi/spf-pinned"
local SPF_PIN_FILE = HOME .. "/.local/share/superfile/pinned.json"

-- Sidebar state lives on _G so the sync entry and the renderer share it.
_G.SpfSide = _G.SpfSide or { focused = false, cursor = 1, items = nil }
local S = _G.SpfSide

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local function basename(url)
	local s = tostring(url)
	return s:match("([^/]+)/*$") or s
end

local function accent() return th.mgr.border_style end
-- Colors from the theme's [spf] section (see ~/.config/omarchy/themed/yazi.toml.tpl).
local function spf(name)
	local t = th.spf
	return (t and t[name]) or ui.Style():fg("reset")
end
local function text() return spf("text") end
local function grey() return spf("grey") end
local function dim() return th.status.perm_sep end
local function fg_of(style) return ui.Style():fg(style:fg() or "reset") end

local function is_dir(path)
	local f = io.open(path, "r")
	if not f then
		return false
	end
	local _, _, code = f:read(1)
	f:close()
	return code == 21 -- EISDIR: it opened, but reading says it's a directory
end

local function lines_of(path)
	local f = io.open(path, "r")
	if not f then
		return {}
	end
	local t = {}
	for l in f:lines() do
		if l ~= "" then
			t[#t + 1] = l
		end
	end
	f:close()
	return t
end

-- A rounded box with optional title on the top border and footer on the
-- bottom border: ╭─┤ title ├────╮ ... ╰────┤ a ├┤ b ├─╯
local function tag(spans, style)
	local line = { ui.Span("┤"):style(style) }
	for _, s in ipairs(spans) do
		line[#line + 1] = s
	end
	line[#line + 1] = ui.Span("├"):style(style)
	return ui.Line(line)
end

local function box(area, opts)
	if area.w < 4 or area.h < 2 then
		return {}
	end
	local style = opts.style or accent()
	local out = { ui.Border(ui.Edge.ALL):area(area):type(ui.Border.ROUNDED):style(style) }
	if opts.title and area.w > 8 then
		local label = ui.truncate(opts.title, { max = area.w - 8 })
		out[#out + 1] = tag({ ui.Span(" " .. label .. " "):style(opts.title_style or text()) }, style)
			:area(ui.Rect { x = area.x + 2, y = area.y, w = area.w - 4, h = 1 })
	end
	if opts.footer and #opts.footer > 0 then
		local parts = {}
		for _, f in ipairs(opts.footer) do
			parts[#parts + 1] = tag({ f }, style)
		end
		out[#out + 1] = ui.Line(parts)
			:area(ui.Rect { x = area.x + 1, y = area.bottom - 1, w = math.max(0, area.w - 2), h = 1 })
			:align(ui.Align.RIGHT)
	end
	return out
end

local function inner(area, padx)
	if area.w < 4 or area.h < 3 then
		return area { w = 0, h = 0 }
	end
	return area:pad(ui.Pad(1, 1 + (padx or 0), 1, 1 + (padx or 0)))
end

local function zero(area) return area { w = 0, h = 0 } end

local function append(dst, src)
	for _, e in ipairs(src) do
		dst[#dst + 1] = e
	end
	return dst
end

---------------------------------------------------------------------------
-- Sidebar items: places, Pinned, Disks
---------------------------------------------------------------------------

local function read_pins()
	local pins, seen = {}, {}
	local function add(p)
		if p and p ~= "" and not seen[p] then
			seen[p] = true
			pins[#pins + 1] = p
		end
	end
	for _, p in ipairs(lines_of(PIN_FILE)) do
		add(p)
	end
	-- Folders pinned in spf itself show up too.
	local f = io.open(SPF_PIN_FILE, "r")
	if f then
		local json = f:read("*a") or ""
		f:close()
		for p in json:gmatch('"location"%s*:%s*"(.-)"') do
			add(p)
		end
		for p in json:gmatch('"(/[^"]*)"') do
			add(p)
		end
	end
	return pins
end

local function read_disks()
	local disks = { "/" }
	for _, l in ipairs(lines_of("/proc/mounts")) do
		local mnt = l:match("^%S+%s+(%S+)")
		if mnt and (mnt:match("^/run/media/") or mnt:match("^/media/") or mnt:match("^/mnt/")) then
			disks[#disks + 1] = mnt:gsub("\\040", " ")
		end
	end
	return disks
end

local function build_items()
	local items = {}
	local function place(name, path, icon, color)
		if is_dir(path) then
			items[#items + 1] = { name = name, path = path, icon = icon, color = color }
		end
	end
	place("Home", HOME, "\u{f015}", "orange")
	place("Desktop", HOME .. "/Desktop", "\u{f108}", "blue")
	place("Downloads", HOME .. "/Downloads", "\u{f019}", "green")
	place("Documents", HOME .. "/Documents", "\u{f15c}", "blue")
	place("Pictures", HOME .. "/Pictures", "\u{f03e}", "magenta")
	place("Videos", HOME .. "/Videos", "\u{f03d}", "red")
	place("Music", HOME .. "/Music", "\u{f001}", "cyan")
	place("Templates", HOME .. "/Templates", "\u{f0c6}", "yellow")
	place("PublicShare", HOME .. "/Public", "\u{f0ac}", "cyan")
	place("Trash", HOME .. "/.local/share/Trash/files", "\u{f1f8}", "red")

	items[#items + 1] = { gap = true }
	items[#items + 1] = { header = "Pinned", icon = "\u{f08d}", color = "red" }
	for _, p in ipairs(read_pins()) do
		items[#items + 1] = { name = basename(p), path = p, icon = "\u{f07b}", color = "folder", pinned = true }
	end

	items[#items + 1] = { gap = true }
	items[#items + 1] = { header = "Disks", icon = "\u{f0a0}", color = "cyan" }
	for _, d in ipairs(read_disks()) do
		items[#items + 1] = { name = d, path = d, icon = "\u{f0a0}", color = "grey" }
	end
	return items
end

local function items()
	if not S.items then
		S.items = build_items()
	end
	return S.items
end

local function selectable(i)
	local it = items()[i]
	return it and it.path ~= nil
end

local function move_cursor(step)
	local list, i = items(), S.cursor
	repeat
		i = i + step
	until i < 1 or i > #list or selectable(i)
	if i >= 1 and i <= #list then
		S.cursor = i
	end
end

---------------------------------------------------------------------------
-- Sidebar component
---------------------------------------------------------------------------

SpfSidebar = { _id = "spf-sidebar" }

function SpfSidebar:new(area, tab)
	local me = setmetatable({ _area = area, _tab = tab }, { __index = self })
	me._inner = inner(area, 0)
	me._list = me._inner { y = me._inner.y + 2, h = math.max(0, me._inner.h - 2) }
	return me
end

function SpfSidebar:reflow() return { self } end
function SpfSidebar:scroll() end
function SpfSidebar:touch() end

function SpfSidebar:click(event, up)
	if up then
		return
	end
	local i = event.y - self._list.y + 1
	local it = items()[i]
	if it and it.path then
		S.cursor, S.focused = i, false
		ya.emit("cd", { Url(it.path) })
	end
end

function SpfSidebar:redraw()
	if self._area.w < 4 then
		return {}
	end
	local out = box(self._area, { style = S.focused and accent() or dim() })
	local a = self._inner
	if a.w <= 0 then
		return out
	end

	out[#out + 1] = ui.Line({
		ui.Span("\u{f07b} "):style(spf("folder")),
		ui.Span("yazi"):style(fg_of(accent())):bold(),
	}):area(a { h = 1 })

	local cwd = tostring(self._tab.current.cwd)
	local lines = {}
	for i, it in ipairs(items()) do
		if it.gap then
			lines[#lines + 1] = ui.Line("")
		elseif it.header then
			local head = " " .. it.icon .. " " .. it.header .. " "
			local rule = string.rep("─", math.max(0, a.w - ui.Line(head):width() - 1))
			lines[#lines + 1] = ui.Line {
				ui.Span(" " .. it.icon .. " "):style(spf(it.color)),
				ui.Span(it.header .. " "):style(fg_of(accent())):bold(),
				ui.Span(rule):style(dim()),
			}
		else
			local here = it.path == cwd
			local cur = S.focused and i == S.cursor
			local name_style = text()
			if here then
				name_style = fg_of(accent()):bold()
			end
			lines[#lines + 1] = ui.Line {
				ui.Span(cur and "\u{f054}" or " "):style(accent()),
				ui.Span(" " .. (it.icon ~= "" and (it.icon .. " ") or "")):style(spf(it.color or "text")),
				ui.Span(ui.truncate(it.name, { max = math.max(1, a.w - 5) })):style(name_style),
			}
		end
	end
	out[#out + 1] = ui.Text(lines):area(self._list)
	return out
end

---------------------------------------------------------------------------
-- Bottom row: Processes, Metadata, Clipboard
---------------------------------------------------------------------------

SpfPanels = { _id = "spf-panels" }

function SpfPanels:new(area) return setmetatable({ _area = area }, { __index = self }) end
function SpfPanels:reflow() return { self } end
function SpfPanels:click() end
function SpfPanels:scroll() end
function SpfPanels:touch() end

local function empty_line(msg)
	return ui.Line { ui.Span("\u{f057} "):fg(th.mgr.count_cut:bg()), ui.Span(msg):style(grey()) }
end

local function readable(size)
	return (ya.readable_size(size or 0):gsub("^([%d%.]+)(%a)", "%1 %2"))
end

function SpfPanels:processes(area)
	local out = box(area, { title = "Processes", style = dim(), title_style = grey() })
	local a = inner(area, 0)
	if a.w == 0 then
		return out
	end
	local summary = cx.tasks.summary
	if summary.total == 0 then
		out[#out + 1] = ui.Text({ empty_line("No processes running") }):area(a)
		return out
	end
	local lines = {}
	for i, snap in ipairs(cx.tasks.snaps) do
		if i > a.h - 2 then
			break
		end
		lines[#lines + 1] = ui.Line {
			ui.Span("\u{f110} "):style(fg_of(accent())),
			ui.Span(ui.truncate(snap.title, { max = math.max(1, a.w - 3) })):style(grey()),
		}
	end
	out[#out + 1] = ui.Text(lines):area(a { h = math.max(0, a.h - 1) })
	local percent = math.floor(summary.percent or 0)
	out[#out + 1] = ui.Gauge()
		:area(a { y = a.bottom - 1, h = 1 })
		:gauge_style(summary.failed == 0 and th.status.progress_normal or th.status.progress_error)
		:percent(percent)
		:label(ui.Span(string.format("%d%%  %d left", percent, summary.total - summary.success)):style(th.status.progress_label))
	return out
end

function SpfPanels:metadata(area)
	local out = box(area, { title = "Metadata", style = dim(), title_style = grey() })
	local a = inner(area, 0)
	local h = cx.active.current.hovered
	if a.w == 0 then
		return out
	end
	if not h then
		out[#out + 1] = ui.Text({ empty_line("No file selected") }):area(a)
		return out
	end

	local cha = h.cha
	local time = math.floor(cha.mtime or 0)
	local rows = {
		{ "Name", h.name or basename(h.url) },
		{ "Size", readable(h:size() or cha.len) },
		{ "Date Modified", time > 0 and os.date("%Y-%m-%d %H:%M:%S %z %Z", time) or "-" },
		{ "Permissions", cha:perm() or "-" },
	}
	if ya.target_family() == "unix" then
		rows[#rows + 1] = { "Owner", ya.user_name(cha.uid) or tostring(cha.uid) }
		rows[#rows + 1] = { "Group", ya.group_name(cha.gid) or tostring(cha.gid) }
	end
	local mime = h:mime()
	if mime and mime ~= "" then
		rows[#rows + 1] = { "Type", mime }
	end

	local label_w, lines = 14, {}
	for i, r in ipairs(rows) do
		if i > a.h then
			break
		end
		lines[#lines + 1] = ui.Line {
			ui.Span(string.format("%-" .. label_w .. "s", r[1])):style(grey()),
			ui.Span(ui.truncate(tostring(r[2]), { max = math.max(1, a.w - label_w) })):style(grey()),
		}
	end
	out[#out + 1] = ui.Text(lines):area(a)
	return out
end

function SpfPanels:clipboard(area)
	local yanked = cx.yanked
	local n = #yanked
	local out = box(area, {
		title = n > 0 and string.format("Clipboard · %d %s", n, yanked.is_cut and "cut" or "copied") or "Clipboard",
		style = dim(),
		title_style = grey(),
	})
	local a = inner(area, 0)
	if a.w == 0 then
		return out
	end
	if n == 0 then
		out[#out + 1] = ui.Text({ empty_line(" No content in clipboard") }):area(a)
		return out
	end
	local icon = yanked.is_cut and "\u{f0c4}" or "\u{f0c5}"
	local color = (yanked.is_cut and th.mgr.count_cut or th.mgr.count_copied):bg()
	local lines, i = {}, 0
	for _, item in pairs(yanked) do
		i = i + 1
		if i == a.h and n > a.h then
			lines[#lines + 1] = ui.Line(ui.Span(string.format("… %d more", n - i + 1)):style(dim()))
			break
		end
		lines[#lines + 1] = ui.Line {
			ui.Span(icon .. " "):fg(color),
			ui.Span(ui.truncate(basename(item.url or item), { max = math.max(1, a.w - 3) })):style(grey()),
		}
	end
	out[#out + 1] = ui.Text(lines):area(a)
	return out
end

function SpfPanels:redraw()
	if self._area.h < 3 then
		return {}
	end
	local c = ui.Layout()
		:direction(H)
		:constraints({ ui.Constraint.Ratio(1, 3), ui.Constraint.Ratio(1, 3), ui.Constraint.Ratio(1, 3) })
		:split(self._area)
	local out = {}
	append(out, self:processes(c[1] { w = c[1].w - 1 }))
	append(out, self:metadata(c[2] { w = c[2].w - 1 }))
	append(out, self:clipboard(c[3]))
	return out
end

---------------------------------------------------------------------------
-- Main row
---------------------------------------------------------------------------

local SORT_NAMES = {
	alphabetical = "Name",
	natural = "Name",
	mtime = "Date",
	btime = "Created",
	size = "Size",
	extension = "Type",
	random = "Random",
	none = "None",
}

local function search_text(tab)
	local folder = tab.current
	if folder.files.filter then
		return tostring(folder.files.filter), true
	elseif tab.finder then
		return tostring(tab.finder), true
	elseif folder.cwd.spec and folder.cwd.spec.is_search then
		return folder.cwd.spec.domain, true
	end
	return "(/) Type something", false
end

function M:setup()
	function Root:layout()
		local bottom = self._area.h >= MIN_ROWS_FOR_BOTTOM and BOTTOM_HEIGHT or 0
		self._chunks = ui.Layout()
			:direction(V)
			:constraints({
				ui.Constraint.Length(Tabs.height()),
				ui.Constraint.Fill(1),
				ui.Constraint.Length(bottom),
			})
			:split(self._area)
	end

	function Root:build()
		self._children = {
			Backdrop:new(self._area),
			Tabs:new(self._chunks[1]),
			Tab:new(self._chunks[2], cx.active),
			SpfPanels:new(self._chunks[3]),
			Modal:new(self._area),
		}
	end

	function Tab:layout()
		local area = self._area
		local side_w = area.w >= MIN_COLS_FOR_SIDEBAR and SIDEBAR_WIDTH + 2 or 0
		local r = rt.mgr.ratio
		local cols = ui.Layout()
			:direction(H)
			:constraints({
				ui.Constraint.Length(side_w),
				ui.Constraint.Ratio(math.max(1, r[2]), math.max(1, r[2]) + r[3]),
				ui.Constraint.Ratio(r[3], math.max(1, r[2]) + r[3]),
			})
			:split(area)

		self._side = cols[1].w > 0 and cols[1] { w = cols[1].w - 1 } or cols[1]
		self._files_box = cols[2]
		-- Files: title row, a rule, the search row, then the list.
		local fi = inner(cols[2], 0)
		self._title_row = fi { h = math.min(1, fi.h) }
		self._rule_y = fi.y + 1
		self._search_row = fi { y = fi.y + 2, h = math.min(1, math.max(0, fi.h - 2)) }
		local list = fi { y = fi.y + 3, h = math.max(0, fi.h - 3) }
		-- Preview: no border, from the top of the row, like spf.
		local preview = cols[3].w > 2 and cols[3]:pad(ui.Pad(0, 1, 0, 1)) or zero(cols[3])
		self._chunks = { zero(area), list, preview }
	end

	function Tab:build()
		local c, tab = self._chunks, self._tab
		self._children = {
			SpfSidebar:new(self._side, tab),
			Current:new(c[2], tab),
			Preview:new(c[3], tab),
			Markers:new(c, tab),
		}

		local b = self._files_box
		local folder = tab.current
		local length = #folder.files
		local sort = SORT_NAMES[tostring(tab.pref.sort_by)] or tostring(tab.pref.sort_by)
		local arrow = tab.pref.sort_reverse and "\u{f0d7}" or "\u{f0d8}"
		local selecting = tab.mode.is_select or tab.mode.is_unset
		local style = S.focused and dim() or accent()

		local base = box(b, {
			style = style,
			footer = {
				ui.Span(arrow .. " " .. sort):style(fg_of(accent())),
				ui.Span((selecting and "\u{f046} Select" or "\u{f06e} Browser")):style(fg_of(selecting and th.mode.select_main or accent())),
				ui.Span(string.format("%d/%d", math.min(folder.cursor + 1, length), length)):style(fg_of(accent())),
			},
		})

		if b.w > 4 and b.h > 4 then
			-- Path row.
			local tr = self._title_row
			base[#base + 1] = ui.Line({
				ui.Span("\u{f07b} "):fg(th.mgr.count_copied:bg()),
				ui.Span(ui.truncate(tostring(folder.cwd), { max = math.max(1, tr.w - 2), rtl = true })):style(fg_of(accent())),
			}):area(tr)
			-- Rule under it, joined to the border: ├──────┤
			base[#base + 1] = ui.Line({
				ui.Span("├" .. string.rep("─", b.w - 2) .. "┤"):style(style),
			}):area(ui.Rect { x = b.x, y = self._rule_y, w = b.w, h = 1 })
			-- Search row.
			local text, active = search_text(tab)
			base[#base + 1] = ui.Line({
				ui.Span("\u{f002} "):fg(th.mgr.count_copied:bg()),
				ui.Span(ui.truncate(text, { max = math.max(1, tr.w - 2) })):style(active and spf("text") or grey()),
			}):area(self._search_row)
		end

		self._base = base
	end

	-- spf's cursor: a chevron before the hovered file, no highlight bar.
	function Entity:padding()
		if not self._file.in_current then
			return ""
		end
		if self._file.is_hovered then
			return ui.Span("\u{f054} "):style(fg_of(accent()))
		end
		return "  "
	end

	-- Icons keep their color on the hovered row as well.
	function Entity:icon()
		local icon = th.icon:match(self._file, { hovered = self._file.is_hovered })
		if not icon then
			return ""
		end
		return ui.Line(icon.text .. " "):style(icon.style)
	end

	-- spf shows no size or date column.
	function Linemode:solo() return "" end
end

---------------------------------------------------------------------------
-- Keys (sync entry): arrows, sidebar focus, pinning
---------------------------------------------------------------------------

-- Files yazi would hand to the editor ($EDITOR, VS Code here). Enter and →
-- leave these alone; `e` opens them in the editor on purpose.
local EDIT_EXTS = {
	txt = 1, md = 1, markdown = 1, rst = 1, log = 1, csv = 1, tsv = 1,
	json = 1, jsonc = 1, json5 = 1, ndjson = 1, yaml = 1, yml = 1, toml = 1, ini = 1, conf = 1, cfg = 1, env = 1,
	xml = 1, html = 1, htm = 1, css = 1, scss = 1, sass = 1, less = 1, svg = 1,
	js = 1, mjs = 1, cjs = 1, jsx = 1, ts = 1, tsx = 1, vue = 1, svelte = 1,
	sh = 1, bash = 1, zsh = 1, fish = 1, lua = 1, py = 1, rb = 1, pl = 1, php = 1,
	c = 1, h = 1, cc = 1, cpp = 1, cxx = 1, hpp = 1, cs = 1, java = 1, kt = 1, go = 1, rs = 1, swift = 1,
	sql = 1, qml = 1, tex = 1, diff = 1, patch = 1, gitignore = 1, lock = 1, desktop = 1, service = 1,
}

local function is_editable(h)
	local mime = h:mime() or ""
	if mime:match("^text/") or mime == "inode/empty"
		or mime:match("^application/json") or mime:match("^application/ndjson")
		or mime:match("javascript") or mime:match("^application/x%-sh")
		or mime:match("^application/toml") or mime:match("^application/x%-yaml")
		or mime:match("^application/xml") then
		return true
	end
	local name = (h.name or tostring(h.url)):lower()
	local ext = name:match("%.([%w_]+)$") or name:match("^%.([%w_]+)$")
	return ext ~= nil and EDIT_EXTS[ext] ~= nil
end

-- Folders are entered; text and code files stay put (press `e` for the
-- editor); anything else (images, video, PDFs, archives...) opens in its app.
local function smart_enter()
	local h = cx.active.current.hovered
	if not h then
		return
	elseif h.cha.is_dir then
		ya.emit("enter", {})
	elseif is_editable(h) then
		ya.notify { title = "yazi", content = "Text file: press e to open it in the editor", timeout = 2 }
	else
		ya.emit("open", { hovered = true })
	end
end

local function sidebar_go()
	local it = items()[S.cursor]
	S.focused = false
	if it and it.path then
		ya.emit("cd", { Url(it.path) })
	end
end

function M:entry(job)
	local action = job.args[1]

	-- hjkl: the sidebar's keys while it has focus, plain yazi otherwise
	-- (h leaves, j/k move, l only enters folders).
	local VIM = { k = "up", j = "down", h = "left", l = "right" }
	if VIM[action] then
		if S.focused then
			action = VIM[action]
		elseif action == "l" then
			ya.emit("enter", {})
			return
		else
			action = VIM[action]
		end
	end

	if action == "sidebar" then
		S.focused = not S.focused
		if S.focused and not selectable(S.cursor) then
			S.cursor = 0
			move_cursor(1)
		end
		ui.render()
		return
	elseif action == "reverse" then
		ya.emit("sort", { reverse = not cx.active.pref.sort_reverse })
		return
	elseif action == "pin" then
		local cwd = tostring(cx.active.current.cwd)
		local pins, kept, found = lines_of(PIN_FILE), {}, false
		for _, p in ipairs(pins) do
			if p == cwd then
				found = true
			else
				kept[#kept + 1] = p
			end
		end
		if not found then
			kept[#kept + 1] = cwd
		end
		os.execute("mkdir -p '" .. PIN_FILE:match("(.*)/") .. "'")
		local f = io.open(PIN_FILE, "w")
		if f then
			f:write(table.concat(kept, "\n") .. (#kept > 0 and "\n" or ""))
			f:close()
		end
		S.items = nil
		ya.notify { title = "Pinned", content = (found and "Unpinned " or "Pinned ") .. cwd, timeout = 2 }
		ui.render()
		return
	end

	if S.focused then
		if action == "up" then
			move_cursor(-1)
		elseif action == "down" then
			move_cursor(1)
		elseif action == "right" or action == "enter" then
			sidebar_go()
		elseif action == "left" or action == "escape" then
			S.focused = false
		end
		ui.render()
		return
	end

	if action == "up" then
		ya.emit("arrow", { -1 })
	elseif action == "down" then
		ya.emit("arrow", { 1 })
	elseif action == "left" then
		ya.emit("leave", {})
	elseif action == "right" then
		smart_enter()
	elseif action == "enter" then
		smart_enter()
	elseif action == "escape" then
		-- Cancel first (visual mode, selection, find, filter, search);
		-- with nothing left to cancel, Esc quits like spf.
		local tab = cx.active
		local folder = tab.current
		local busy = tab.mode.is_select or tab.mode.is_unset
			or #tab.selected > 0
			or tab.finder ~= nil
			or folder.files.filter ~= nil
			or (folder.cwd.spec and folder.cwd.spec.is_search)
		if busy then
			ya.emit("escape", {})
		else
			ya.emit("quit", {})
		end
	end
end

return M
