local SQ3 = require("lua-ljsqlite3/init")
local logger = require("logger")
local util = require("util")

local M = {}
local db
local statements = {}
local unavailable = false
local did_log_error = false
local tone_marks = { ["ˉ"] = true, ["ˊ"] = true, ["ˇ"] = true, ["ˋ"] = true, ["˙"] = true }

local function logError(err)
    if not did_log_error then
        did_log_error = true
        logger.err("Bopomofo dictionary unavailable:", err)
    end
end

local function parseCode(code)
    if type(code) ~= "string" then return end
    local symbols, tones = {}, {}
    local bytes, tone_count = 0, 0
    for char in code:gmatch(util.UTF8_CHAR_PATTERN) do
        bytes = bytes + #char
        if tone_marks[char] then
            if #symbols == 0 or tones[#symbols] then return end
            tones[#symbols] = char
            tone_count = tone_count + 1
        elseif #char == 3 and ((char >= "ㄅ" and char <= "ㄯ") or (char >= "ㆠ" and char <= "ㆿ")) then
            symbols[#symbols + 1] = char
        else
            return
        end
    end
    if bytes == #code and #symbols > 0 then
        return table.concat(symbols), tones, tone_count
    end
end

local function matchesTones(code, tones, tone_count)
    if tone_count == 0 then return true end
    local position = 0
    -- The generator marks every syllable boundary, including first tones.
    for char in code:gmatch(util.UTF8_CHAR_PATTERN) do
        if tone_marks[char] then
            if tones[position] then
                if tones[position] ~= char then return false end
                tone_count = tone_count - 1
                if tone_count == 0 then return true end
            end
        else
            position = position + 1
        end
    end
    return false
end

local function getDatabase()
    if db then return db end
    if unavailable then return nil end
    local source = debug.getinfo(1, "S").source:sub(2)
    local path = source:gsub("%.lua$", ".sqlite3")
    local ok, result = pcall(SQ3.open, path, "ro")
    if not ok then
        unavailable = true
        logError(result)
        return nil
    end
    pcall(result.exec, result, "PRAGMA temp_store = MEMORY; PRAGMA cache_size = -2000;")
    db = result
    return db
end

local function closeDatabase()
    for _, statement in pairs(statements) do
        pcall(statement.close, statement)
    end
    statements = {}
    if db then
        pcall(db.close, db)
        db = nil
    end
end

local function getStatement(database, sql)
    local statement = statements[sql]
    if not statement then
        statement = database:prepare(sql)
        statements[sql] = statement
    end
    return statement
end

local function appendRows(database, sql, value, upper, target_count, results, seen, tones, tone_count)
    local statement = getStatement(database, sql)
    statement:reset()
    if upper then
        statement:bind(value, upper)
    else
        statement:bind(value)
    end
    for row in statement:rows() do
        local candidate = row[1]
        if not seen[candidate] and matchesTones(row[2], tones, tone_count) then
            seen[candidate] = true
            results[#results + 1] = candidate
            if #results >= target_count then break end
        end
    end
    statement:reset()
end

function M.hasExact(code)
    local plain, tones, tone_count = parseCode(code)
    if not plain then return false end
    local database = getDatabase()
    if not database then return false end

    local ok, found = pcall(function()
        local statement = getStatement(database, "SELECT code FROM candidates WHERE toneless = ?")
        statement:reset()
        statement:bind(plain)
        for row in statement:rows() do
            if matchesTones(row[1], tones, tone_count) then
                statement:reset()
                return true
            end
        end
        statement:reset()
        return false
    end)
    if not ok then
        unavailable = true
        logError(found)
        closeDatabase()
        return false
    end
    return found
end

-- `code` is the displayed Bopomofo input with syllables concatenated.
-- Offset is zero-based, matching the keyboard's candidate paging.
-- Simplified candidates retain the order of their original Taiwan spellings.
function M.lookup(code, limit, offset, simplified, exact_only)
    local plain, tones, tone_count = parseCode(code)
    if not plain then return {} end
    limit = tonumber(limit) or 9
    offset = tonumber(offset) or 0
    limit = math.floor(limit)
    offset = math.floor(offset)
    if limit < 1 or offset < 0 then return {} end
    if limit > 100 then limit = 100 end
    local wanted = offset + limit
    local database = getDatabase()
    if not database then return {} end

    local ok, result = pcall(function()
        local results, seen = {}, {}
        local selection = simplified and "SELECT COALESCE(simplified, candidate), code" or "SELECT candidate, code"
        local order = " ORDER BY frequency DESC, candidate COLLATE BINARY"
        appendRows(database,
            selection .. " FROM candidates WHERE toneless = ?" .. order,
            plain, nil, wanted, results, seen, tones, tone_count)
        if not exact_only and #results < wanted then
            appendRows(database,
                selection .. " FROM candidates WHERE toneless > ? AND toneless < ?" .. order,
                plain, plain .. "\255", wanted, results, seen, tones, tone_count)
        end
        local page = {}
        for i = offset + 1, math.min(wanted, #results) do
            page[#page + 1] = results[i]
        end
        return page
    end)
    if not ok then
        unavailable = true
        logError(result)
        closeDatabase()
        return {}
    end
    return result
end

return M
