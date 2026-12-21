-- superfile-style panels (previous single-frame look: require("spf-border"):setup())
require("spf-look"):setup()

-- Header: user@host badge before the path.
Header:children_add(function()
	if ya.target_family() ~= "unix" then
		return ""
	end
	return ui.Line {
		ui.Span(" " .. ya.user_name() .. "@" .. ya.host_name() .. " "):style(th.tabs.active),
		ui.Span(" "),
	}
end, 500, Header.LEFT)

-- File list: size and last-modified date side by side.
function Linemode:size_mtime()
	local time = math.floor(self._file.cha.mtime or 0)
	local date = ""
	if time > 0 then
		date = os.date("%Y") == os.date("%Y", time) and os.date("%b %d %H:%M", time) or os.date("%b %d  %Y", time)
	end
	local size = self._file:size()
	local s = size and ya.readable_size(size) or ""
	if s == "" then
		local folder = cx.active:history(self._file.url)
		s = folder and tostring(#folder.files) or ""
	end
	return string.format("%6s  %s", s, date)
end

-- Status bar: owner and modified time of the hovered file, before the permissions.
Status:children_add(function()
	local h = cx.active.current.hovered
	if not h or ya.target_family() ~= "unix" then
		return ""
	end
	local time = math.floor(h.cha.mtime or 0)
	local user = ya.user_name(h.cha.uid) or tostring(h.cha.uid)
	local group = ya.group_name(h.cha.gid) or tostring(h.cha.gid)
	return ui.Line {
		ui.Span(user):style(th.status.perm_read),
		ui.Span(group ~= user and (":" .. group) or ""):style(th.status.perm_write),
		ui.Span(time > 0 and ("  " .. os.date("%Y-%m-%d %H:%M", time)) or ""):style(th.status.perm_sep),
		ui.Span("  "),
	}
end, 500, Status.RIGHT)

-- Git status signs next to files in a repository (plugin: yazi-rs/plugins:git).
require("git"):setup { order = 1500 }
