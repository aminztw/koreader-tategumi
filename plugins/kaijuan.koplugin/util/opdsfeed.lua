local StringUtil = require("kaijuan.util.stringutil")

-- 解析 OPDS 1.2 Atom Feed，同時支援書籍 acquisition 與多層分類目錄 subsection/navigation
local OpdsFeed = {}

local ACQUISITIONS = {
    ["http://opds-spec.org/acquisition"] = true,
    ["http://opds-spec.org/acquisition/open-access"] = true,
}

local THUMBNAILS = {
    ["http://opds-spec.org/image/thumbnail"] = true,
    ["http://opds-spec.org/thumbnail"] = true,
    ["x-stanza-cover-image-thumbnail"] = true,
}

local IMAGES = {
    ["http://opds-spec.org/image"] = true,
    ["http://opds-spec.org/cover"] = true,
    ["x-stanza-cover-image"] = true,
}

local function attributes(tag)
    local found = {}
    for name, __, value in tag:gmatch("([%w_.:-]+)%s*=%s*([\"'])(.-)%2") do
        found[(name:gsub("^.*:", "")):lower()] = StringUtil.convertHtmlToText(value)
    end
    return found
end

local function elementPattern(name)
    return "(<" .. name .. "%f[%s>][^>]*>)(.-)</" .. name .. ">"
end

local function element(xml, name)
    return (select(2, xml:match(elementPattern(name))))
end

local function shownText(tag, value)
    value = StringUtil.convertHtmlToText((value:gsub("<[^>]*>", "")))
    if (attributes(tag).type or ""):lower() == "html" then
        value = value:gsub("<[^>]*>", "")
    end
    value = StringUtil.trim(StringUtil.collapseWhitespace(value))
    return value ~= "" and value or nil
end

local function text(xml, name)
    local tag, value = xml:match(elementPattern(name))
    return tag and shownText(tag, value)
end

local function links(xml)
    local found = {}
    for tag in xml:gmatch("<link%s[^>]*>") do
        local attrs = attributes(tag)
        if attrs.href then
            table.insert(found, {
                rel = attrs.rel and attrs.rel:lower() or nil,
                href = StringUtil.trim(attrs.href),
                type = attrs.type and attrs.type:lower() or nil,
                title = attrs.title,
                length = tonumber(attrs.length),
            })
        end
    end
    return found
end

local WINDOWS_ENCODINGS = { ["iso-8859-1"] = true, ["latin1"] = true, ["windows-1252"] = true, ["cp1252"] = true }
local WINDOWS_CHARACTERS = {}
for character in
    ("€?‚ƒ„…†‡ˆ‰Š‹Œ?Ž??‘’“”•–—˜™š›œ?žŸ"):gmatch(
        "[%z\1-\127\194-\244][\128-\191]*"
    )
do
    table.insert(WINDOWS_CHARACTERS, character)
end

local function toUtf8(body)
    local encoding = body:match("^%s*<%?xml[^>]*%sencoding%s*=%s*[\"']([^\"']+)")
    if not (encoding and WINDOWS_ENCODINGS[encoding:lower()]) then
        return body
    end
    return (
        body:gsub("[\128-\255]", function(character)
            local byte = character:byte()
            if byte < 160 then
                return WINDOWS_CHARACTERS[byte - 127]
            end
            return byte < 192 and "\194" .. character or "\195" .. string.char(byte - 64)
        end)
    )
end

local function isAcquisitionLink(link)
    return link.rel ~= nil and ACQUISITIONS[link.rel] == true
end

local function isFolderLink(link)
    local link_type = link.type or ""
    if link_type:find("application/atom+xml", 1, true) then
        if link.rel == "self" or link.rel == "next" or link.rel == "previous" or link.rel == "search" then
            return false
        end
        return true
    end
    return link.rel == "subsection"
end

function OpdsFeed.parse(body, base_url)
    if type(body) ~= "string" then
        return nil
    end
    body = toUtf8(body)
    body = body:gsub("<!%-%-.-%-%->", "")
    body = body:gsub("<!%[CDATA%[(.-)%]%]>", function(cdata)
        return (cdata:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
    end)
    body = body:gsub("<(/?)[%w_.-]+:([%w_.-]+)", "<%1%2")
    if not body:find("<feed[%s>]") then
        return nil
    end

    local feed = {
        entries = {},
        books = {},
        folders = {},
    }
    local head = body:gsub("<entry%f[%s>].-</entry>", "")
    feed.title = text(head, "title")
    feed.author_uri = text(element(head, "author") or "", "uri")
    feed.links = links(head)

    for __, link in ipairs(feed.links) do
        if link.rel == "next" and not feed.next_url then
            feed.next_url = base_url and StringUtil.absoluteUrl(base_url, link.href) or link.href
        elseif link.rel == "search" and not feed.search_url then
            feed.search_url = base_url and StringUtil.absoluteUrl(base_url, link.href) or link.href
        end
    end

    for entry_xml in body:gmatch("<entry%f[%s>].-</entry>") do
        local entry_links = links(entry_xml)
        local acquisitions = {}
        local folder_url
        local thumbnail, image

        for __, link in ipairs(entry_links) do
            local resolved = base_url and StringUtil.absoluteUrl(base_url, link.href) or link.href
            if isAcquisitionLink(link) then
                table.insert(acquisitions, {
                    url = resolved,
                    rel = link.rel,
                    type = link.type,
                    title = link.title,
                    length = link.length,
                })
            elseif THUMBNAILS[link.rel] and not thumbnail then
                thumbnail = resolved
            elseif IMAGES[link.rel] and not image then
                image = resolved
            elseif not folder_url and isFolderLink(link) then
                folder_url = resolved
            end
        end

        local authors = {}
        for __, author_xml in entry_xml:gmatch(elementPattern("author")) do
            local name = text(author_xml, "name")
            if name then
                table.insert(authors, name)
            end
        end

        local languages = {}
        for tag, lang in entry_xml:gmatch(elementPattern("language")) do
            local val = shownText(tag, lang)
            if val then
                table.insert(languages, val)
            end
        end

        local is_folder = (#acquisitions == 0) and (folder_url ~= nil)
        local entry = {
            id = text(entry_xml, "id"),
            title = text(entry_xml, "title"),
            summary = text(entry_xml, "summary") or text(entry_xml, "content"),
            authors = authors,
            languages = languages,
            issued = text(entry_xml, "issued") or text(entry_xml, "date"),
            published = text(entry_xml, "published"),
            links = entry_links,
            acquisitions = acquisitions,
            thumbnail = thumbnail,
            image = image,
            is_folder = is_folder,
            folder_url = is_folder and folder_url or nil,
        }

        table.insert(feed.entries, entry)
        if is_folder then
            table.insert(feed.folders, entry)
        elseif #acquisitions > 0 then
            table.insert(feed.books, entry)
        end
    end

    return feed
end

function OpdsFeed.searchTemplate(body)
    if type(body) ~= "string" then
        return nil
    end
    body = body:gsub("<(/?)[%w_.-]+:([%w_.-]+)", "<%1%2")
    for tag in body:gmatch("<Url%s[^>]*>") do
        local attrs = attributes(tag)
        if attrs.template and attrs.type and attrs.type:lower():find("application/atom+xml", 1, true) then
            return StringUtil.trim(attrs.template)
        end
    end
    return nil
end

return OpdsFeed
