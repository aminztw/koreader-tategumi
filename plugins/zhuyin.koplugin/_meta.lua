local plugin_dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]") or "."
local ok, L = pcall(dofile, plugin_dir .. "/zhuyin_l10n.lua")
if not ok or type(L) ~= "function" then
    L = require("gettext")
end

return {
    fullname = L("Zhuyin keyboard"),
    description = L("Traditional Chinese Zhuyin (Bopomofo) virtual keyboard with offline phrase dictionary, Traditional/Simplified switching, and choice history."),
}
