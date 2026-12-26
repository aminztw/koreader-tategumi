-- 安全載入入口：安裝專屬 kaijuan.* 模組載入器並使用 xpcall 保護，避免影響 KOReader 啟動
local logger = require("logger")

local src = debug.getinfo(1, "S").source
local plugin_dir = (src:sub(1, 1) == "@" and src:sub(2):match("^(.*)[/\\][^/\\]+$")) or "."

local loader_ok, Loader = xpcall(dofile, debug.traceback, plugin_dir .. "/kaijuan_loader.lua")
if not loader_ok or type(Loader) ~= "table" or type(Loader.install) ~= "function" then
    logger.err("KaiJuan:", "無法載入模組載入器：", tostring(Loader))
    return nil
end
Loader.install(plugin_dir)

local loaded, KaiJuan = xpcall(require, debug.traceback, "kaijuan.kaijuan")
if not loaded or type(KaiJuan) ~= "table" then
    logger.err("KaiJuan:", "無法載入中文書城外掛：", tostring(KaiJuan))
    return nil
end

local orig_init = KaiJuan.init
function KaiJuan:init()
    local ok, err = xpcall(orig_init, debug.traceback, self)
    if not ok then
        logger.err("KaiJuan:", "中文書城外掛啟動失敗：", tostring(err))
    end
end

return KaiJuan
