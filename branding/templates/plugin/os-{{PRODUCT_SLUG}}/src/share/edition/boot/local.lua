-- {{PRODUCT_NAME}}: short boot menu. Copied to /boot/lua by the edition boot hook.
-- The full FreeBSD menu stays available under "More options". Any problem in here
-- is ignored, so the normal menu and start always work.
pcall(function()
	local core = require("core")
	local color = require("color")
	local menu = require("menu")
	local all = menu.welcome.all_entries
	-- With a screen and a serial port the system asks its question only on the serial
	-- port. So recovery uses the screen alone, and serial has its own entry.
	local consoles = loader.getenv("console") or ""
	local serial = consoles:find("comconsole") ~= nil
	local screen = consoles:find("efi") and "efi" or consoles:find("vidconsole") and "vidconsole"
	local function recovery()
		if serial and screen then
			pcall(function()
				loader.unsetenv("boot_serial")
				loader.unsetenv("boot_multicons")
				loader.setenv("console", screen)
			end)
		end
		return all.single_user.func()
	end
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
				func = recovery,
				alias = {"s", "S"},
			},
			{
				entry_type = core.MENU_ENTRY,
				name = "Recovery mode (serial port)",
				visible = function() return serial and screen and true or false end,
				func = all.single_user.func,
				alias = {"p", "P"},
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
