local ok_util, util = pcall(require, "util")
if not ok_util then
    util = {}
end

local StringUtil = {}

function StringUtil.assertValidString(text)
    return type(text) == "string" and text ~= ""
end

function StringUtil.trim(text)
    if not StringUtil.assertValidString(text) then
        return ""
    end
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

function StringUtil.collapseWhitespace(text)
    if not StringUtil.assertValidString(text) then
        return ""
    end
    return (text:gsub("%s+", " "))
end

function StringUtil.joinDetails(...)
    local parts = {}
    for i = 1, select("#", ...) do
        local part = select(i, ...)
        if StringUtil.assertValidString(part) then
            table.insert(parts, part)
        end
    end
    return table.concat(parts, " · ")
end

function StringUtil.urlEncode(str)
    if type(str) ~= "string" then
        str = tostring(str or "")
    end
    if util.urlEncode then
        return util.urlEncode(str)
    end
    str = str:gsub("\n", "\r\n")
    str = str:gsub("([^%w%-_.~])", function(c)
        return string.format("%%%02X", string.byte(c))
    end)
    return str
end

local function codepointToUtf8(cp)
    if cp < 0 or cp > 0x10FFFF then
        return "?"
    elseif cp < 0x80 then
        return string.char(cp)
    elseif cp < 0x800 then
        return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + (cp % 0x40))
    elseif cp < 0x10000 then
        return string.char(
            0xE0 + math.floor(cp / 0x1000),
            0x80 + (math.floor(cp / 0x40) % 0x40),
            0x80 + (cp % 0x40)
        )
    end
    return string.char(
        0xF0 + math.floor(cp / 0x40000),
        0x80 + (math.floor(cp / 0x1000) % 0x40),
        0x80 + (math.floor(cp / 0x40) % 0x40),
        0x80 + (cp % 0x40)
    )
end

local NAMED_ENTITIES = {
    amp = "&",
    lt = "<",
    gt = ">",
    quot = '"',
    apos = "'",
    nbsp = " ",
}

function StringUtil.convertHtmlToText(text)
    if not StringUtil.assertValidString(text) then
        return ""
    end
    if util.htmlEntitiesToUtf8 then
        return util.htmlEntitiesToUtf8(text)
    end
    return (
        text:gsub("&(#?x?[%w]+);", function(entity)
            if NAMED_ENTITIES[entity] then
                return NAMED_ENTITIES[entity]
            elseif entity:sub(1, 2) == "#x" or entity:sub(1, 2) == "#X" then
                local cp = tonumber(entity:sub(3), 16)
                return cp and codepointToUtf8(cp) or "&" .. entity .. ";"
            elseif entity:sub(1, 1) == "#" then
                local cp = tonumber(entity:sub(2), 10)
                return cp and codepointToUtf8(cp) or "&" .. entity .. ";"
            end
            return "&" .. entity .. ";"
        end)
    )
end

function StringUtil.stripTags(text)
    if not StringUtil.assertValidString(text) then
        return ""
    end
    return StringUtil.trim(StringUtil.collapseWhitespace(StringUtil.convertHtmlToText(text:gsub("<[^>]+>", " "))))
end

function StringUtil.isSafeUrl(url)
    if type(url) ~= "string" then
        return false
    end
    if not url:match("^https?://[^%s<>\"']+$") then
        return false
    end
    if url:find("[%z\1-\31\127]") then
        return false
    end
    return true
end

function StringUtil.siteOf(url)
    if type(url) ~= "string" then
        return nil
    end
    local scheme, authority = url:match("^(https?)://([^/?#]+)")
    if not scheme or not authority then
        return nil
    end
    authority = authority:lower()
    if scheme == "http" then
        authority = authority:gsub(":80$", "")
    elseif scheme == "https" then
        authority = authority:gsub(":443$", "")
    end
    return scheme:lower() .. "://" .. authority
end

function StringUtil.absoluteUrl(base_url, href)
    if not StringUtil.assertValidString(href) then
        return nil
    end
    href = StringUtil.trim(href)
    if href:match("^https?://") then
        return href
    end
    if not StringUtil.assertValidString(base_url) then
        return nil
    end
    local scheme, authority, base_path = base_url:match("^(https?)://([^/?#]+)([^?#]*)")
    if not scheme or not authority then
        return nil
    end
    if href:sub(1, 2) == "//" then
        return scheme .. ":" .. href
    end
    if href:sub(1, 1) == "/" then
        return scheme .. "://" .. authority .. href
    end
    if href:sub(1, 1) == "?" then
        local path = base_path ~= "" and base_path or "/"
        return scheme .. "://" .. authority .. path .. href
    end
    local dir = base_path:match("^(.*/)") or "/"
    return scheme .. "://" .. authority .. dir .. href
end

function StringUtil.shorten(text, max_width)
    if not StringUtil.assertValidString(text) then
        return ""
    end
    local width, fits = 0, 0
    for position, char in text:gmatch("()([%z\1-\127\194-\244][\128-\191]*)") do
        local b = char:byte()
        width = width + (b >= 0xE3 and 2 or 1)
        if width > max_width then
            return (text:sub(1, fits):gsub("%s+$", "")) .. "…"
        elseif width < max_width then
            fits = position + #char - 1
        end
    end
    return text
end

return StringUtil
