local src = debug.getinfo(1, "S").source
local plugin_dir = src:sub(1, 1) == "@" and src:sub(2):match("^(.*)[/\\][^/\\]+$") or "."
local l10n = dofile(plugin_dir .. "/zhdict_l10n.lua")

return {
    fullname = l10n("Pocket Dictionary"),
    description = l10n("Standalone offline dictionary with Chinese Traditional/Simplified, variant-character, and erhua lookup."),
    version = "1.3.0",
}
