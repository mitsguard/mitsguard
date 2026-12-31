-- {{PRODUCT_NAME}}: short boot menu. Copied to /boot/lua by the edition boot hook.
-- The full FreeBSD menu stays available under "More options". Any problem in here
-- is ignored, so the normal menu and start always work.
pcall(function()
	local core = require("core")
	local color = require("color")
	local menu = require("menu")
	local all = menu.welcome.all_entries
	local full = { entries = menu.welcome.entries }
	menu.welcome.entries = function()
		return {
			{
				entry_type = core.MENU_ENTRY,
				name = "Start {{PRODUCT_NAME}} " .. color.highlight("[Enter]"),
				func = all.multi_user.func,
				alias = {"b", "B"},
			},
			{
				entry_type = core.MENU_ENTRY,
				name = "Recovery mode (lost password)",
				func = all.single_user.func,
				alias = {"s", "S"},
			},
			{
				entry_type = core.MENU_ENTRY,
				name = "Restart the computer",
				func = all.reboot.func,
				alias = {"r", "R"},
			},
			{ entry_type = core.MENU_SEPARATOR },
			{
				entry_type = core.MENU_SUBMENU,
				name = "More options",
				submenu = full,
				alias = {"o", "O"},
			},
		}
	end
end)
