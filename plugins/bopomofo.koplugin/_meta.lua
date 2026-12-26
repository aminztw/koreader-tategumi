local plugin_dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]") or "."
local ok, L = pcall(dofile, plugin_dir .. "/bopomofo_l10n.lua")
if not ok or type(L) ~= "function" then
    L = require("gettext")
end

return {
    fullname = L("Bopomofo (Zhuyin) keyboard"),
    description = L("Traditional Chinese Bopomofo (Zhuyin) virtual keyboard with offline phrase dictionary, Traditional/Simplified switching, and choice history."),
    version = "2.0.3",
}
