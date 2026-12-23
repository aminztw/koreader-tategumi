local Converter = {}
Converter.__index = Converter

local DEFAULT_MAX_INPUT_CHARS = 32
local DEFAULT_MAX_CANDIDATES = 6

local function splitUtf8(str)
    local chars = {}
    local i = 1
    local len = #str
    while i <= len do
        local b = str:byte(i)
        local char_len
        if b < 0x80 then
            char_len = 1
        elseif b < 0xE0 then
            char_len = 2
        elseif b < 0xF0 then
            char_len = 3
        else
            char_len = 4
        end
        local stop = i + char_len - 1
        if stop > len then
            stop = len
        end
        chars[#chars + 1] = str:sub(i, stop)
        i = stop + 1
    end
    return chars
end

local function utf8Len(str)
    local count = 0
    for i = 1, #str do
        local b = str:byte(i)
        if b < 0x80 or b >= 0xC0 then
            count = count + 1
        end
    end
    return count
end

local function utf8Codepoint(ch)
    local b1, b2, b3, b4 = ch:byte(1, 4)
    if not b1 then return 0 end
    if b1 < 0x80 then
        return b1
    elseif b1 < 0xE0 and b2 then
        return (b1 - 0xC0) * 0x40 + (b2 - 0x80)
    elseif b1 < 0xF0 and b2 and b3 then
        return ((b1 - 0xE0) * 0x40 + (b2 - 0x80)) * 0x40 + (b3 - 0x80)
    elseif b2 and b3 and b4 then
        return (((b1 - 0xF0) * 0x40 + (b2 - 0x80)) * 0x40 + (b3 - 0x80)) * 0x40 + (b4 - 0x80)
    end
    return 0
end

local function isKanaCodepoint(cp)
    return (cp >= 0x3040 and cp <= 0x309F)
        or (cp >= 0x30A0 and cp <= 0x30FF)
        or (cp >= 0xFF66 and cp <= 0xFF9D)
end

local function isHanCodepoint(cp)
    return (cp >= 0x4E00 and cp <= 0x9FFF)
        or (cp >= 0x3400 and cp <= 0x4DBF)
        or (cp >= 0xF900 and cp <= 0xFAFF)
        or (cp >= 0x20000 and cp <= 0x2FA1F)
end

local function inspectChars(chars)
    local has_han = false
    for i = 1, #chars do
        local cp = utf8Codepoint(chars[i])
        if isKanaCodepoint(cp) then
            return false, true
        end
        if not has_han and isHanCodepoint(cp) then
            has_han = true
        end
    end
    return has_han, false
end

local function parseTargets(val)
    local targets = {}
    for item in val:gmatch("%S+") do
        targets[#targets + 1] = item
    end
    return targets
end

local function convertGreedy(chars, phrase_map, char_map, max_len)
    local n = #chars
    if n == 0 then return "" end
    local out = {}
    local i = 1
    while i <= n do
        local matched = false
        local upper = n - i + 1
        if max_len < upper then
            upper = max_len
        end
        for l = upper, 2, -1 do
            local sub = table.concat(chars, "", i, i + l - 1)
            local replacement = phrase_map[sub]
            if replacement then
                out[#out + 1] = replacement
                i = i + l
                matched = true
                break
            end
        end
        if not matched then
            local ch = chars[i]
            local mapped = char_map[ch]
            out[#out + 1] = (mapped and mapped[1]) or ch
            i = i + 1
        end
    end
    return table.concat(out)
end

function Converter:new(tsv_path)
    return setmetatable({
        tsv_path = tsv_path,
        loaded = false,
        tables = nil,
    }, self)
end

function Converter:ensureLoaded()
    if self.loaded then
        return self.tables
    end
    local fh, err = io.open(self.tsv_path, "r")
    if not fh then
        error("zhdict: failed to open conversion table '" .. tostring(self.tsv_path) .. "': " .. tostring(err))
    end

    local tables = {
        s2t_char = {},
        t2s_char = {},
        s2t_phrase = {},
        t2s_phrase = {},
        var_char = {},
        var_phrase = {},
        max_s2t_len = 2,
        max_t2s_len = 2,
        max_var_len = 2,
    }

    local section
    for raw_line in fh:lines() do
        local line = raw_line:gsub("\r$", "")
        if line ~= "" and line:byte(1) ~= 35 then
            local sec = line:match("^%[([a-z0-9_]+)%]$")
            if sec then
                section = sec
            elseif section then
                local key, val = line:match("^([^\t]+)\t(.+)$")
                if key and val then
                    if section == "s2t_char" or section == "t2s_char" or section == "var_char" then
                        tables[section][key] = parseTargets(val)
                    elseif section == "s2t_phrase" then
                        tables.s2t_phrase[key] = val
                        local key_len = utf8Len(key)
                        if key_len > tables.max_s2t_len then tables.max_s2t_len = key_len end
                    elseif section == "t2s_phrase" then
                        tables.t2s_phrase[key] = val
                        local key_len = utf8Len(key)
                        if key_len > tables.max_t2s_len then tables.max_t2s_len = key_len end
                    elseif section == "var_phrase" then
                        tables.var_phrase[key] = val
                        local key_len = utf8Len(key)
                        if key_len > tables.max_var_len then tables.max_var_len = key_len end
                    end
                end
            end
        end
    end
    fh:close()

    self.tables = tables
    self.loaded = true
    return tables
end

function Converter:lookupCandidates(text, opts)
    opts = opts or {}
    if opts.enabled == false then
        return nil
    end
    if type(text) ~= "string" or text == "" then
        return nil
    end

    local chars = splitUtf8(text)
    local n = #chars
    if n == 0 or n > DEFAULT_MAX_INPUT_CHARS then
        return nil
    end

    local has_han, has_kana = inspectChars(chars)
    if has_kana or not has_han then
        return nil
    end

    local s2t_t2s_enabled = opts.s2t_t2s ~= false
    local direction = opts.direction or "both"
    local do_s2t = s2t_t2s_enabled and (direction == "both" or direction == "s2t")
    local do_t2s = s2t_t2s_enabled and (direction == "both" or direction == "t2s")
    local variants_enabled = opts.variants ~= false
    local erhua_enabled = opts.erhua ~= false
    if not do_s2t and not do_t2s and not variants_enabled and not erhua_enabled then
        return nil
    end

    local tables = self:ensureLoaded()
    local max_candidates = opts.max_candidates or DEFAULT_MAX_CANDIDATES
    local candidates = {}
    local seen = { [text] = true }

    local function addCandidate(candidate)
        if not candidate or candidate == "" or seen[candidate] or #candidates >= max_candidates then
            return
        end
        seen[candidate] = true
        candidates[#candidates + 1] = candidate
    end

    local function collectForms(input_chars)
        local input_len = #input_chars
        local var_form
        if variants_enabled then
            var_form = convertGreedy(input_chars, tables.var_phrase, tables.var_char, tables.max_var_len)
            addCandidate(var_form)
            if input_len == 1 then
                local v_targets = tables.var_char[input_chars[1]]
                if v_targets then
                    for i = 1, math.min(#v_targets, 3) do
                        addCandidate(v_targets[i])
                    end
                end
            end
        end

        if do_s2t or do_t2s then
            if do_s2t then
                local s2t_form = convertGreedy(input_chars, tables.s2t_phrase, tables.s2t_char, tables.max_s2t_len)
                if variants_enabled then
                    local norm_s2t = convertGreedy(splitUtf8(s2t_form), tables.var_phrase, tables.var_char, tables.max_var_len)
                    addCandidate(norm_s2t)
                end
                addCandidate(s2t_form)
            end

            if do_t2s then
                local t2s_form = convertGreedy(input_chars, tables.t2s_phrase, tables.t2s_char, tables.max_t2s_len)
                addCandidate(t2s_form)

                if var_form and var_form ~= table.concat(input_chars) then
                    addCandidate(convertGreedy(splitUtf8(var_form), tables.t2s_phrase, tables.t2s_char, tables.max_t2s_len))
                end
            end

            if input_len == 1 then
                local ch = input_chars[1]
                if do_s2t then
                    local s2t_targets = tables.s2t_char[ch]
                    if s2t_targets then
                        for i = 1, math.min(#s2t_targets, 3) do
                            local alt = s2t_targets[i]
                            if variants_enabled then
                                local alt_vars = tables.var_char[alt]
                                if alt_vars and alt_vars[1] then
                                    addCandidate(alt_vars[1])
                                end
                            end
                            addCandidate(alt)
                        end
                    end
                end
                if do_t2s then
                    local t2s_targets = tables.t2s_char[ch]
                    if t2s_targets then
                        for i = 1, math.min(#t2s_targets, 2) do
                            addCandidate(t2s_targets[i])
                        end
                    end
                end
            end
        end
    end

    collectForms(chars)

    if erhua_enabled and n >= 2 and (chars[n] == "兒" or chars[n] == "儿") then
        local stem_chars = {}
        for i = 1, n - 1 do
            stem_chars[i] = chars[i]
        end
        addCandidate(table.concat(stem_chars))
        collectForms(stem_chars)
    end

    if #candidates == 0 then
        return nil
    end
    return candidates
end

local ENGLISH_IRREGULAR = {
    went = "go",
    gone = "go",
    was = "be",
    were = "be",
    been = "be",
    had = "have",
    did = "do",
    done = "do",
    said = "say",
    made = "make",
    took = "take",
    taken = "take",
    came = "come",
    saw = "see",
    seen = "see",
    knew = "know",
    known = "know",
    got = "get",
    gotten = "get",
    gave = "give",
    given = "give",
    found = "find",
    thought = "think",
    told = "tell",
    became = "become",
    felt = "feel",
    left = "leave",
    brought = "bring",
    began = "begin",
    begun = "begin",
    kept = "keep",
    held = "hold",
    wrote = "write",
    written = "write",
    stood = "stand",
    heard = "hear",
    met = "meet",
    ran = "run",
    children = "child",
    men = "man",
    women = "woman",
    feet = "foot",
    teeth = "tooth",
    mice = "mouse",
    people = "person",
    better = "good",
    best = "good",
    worse = "bad",
    worst = "bad",
}

local function isAsciiVowel(ch)
    return ch == "a" or ch == "e" or ch == "i" or ch == "o" or ch == "u"
end

function Converter.englishCandidates(word)
    if type(word) ~= "string" then
        return {}
    end
    local len = #word
    if len < 3 or len > 32 or not word:match("^[A-Za-z]+$") then
        return {}
    end

    local w = word:lower()
    local out = {}
    local seen = { [w] = true }

    local function add(cand)
        if not cand or #cand < 2 or seen[cand] or #out >= 4 then
            return
        end
        seen[cand] = true
        out[#out + 1] = cand
    end

    local irr = ENGLISH_IRREGULAR[w]
    if irr then
        add(irr)
    end

    if len >= 5 and w:sub(-3) == "ies" then
        add(w:sub(1, -4) .. "y")
    elseif len >= 5 and w:sub(-3) == "ves" then
        add(w:sub(1, -4) .. "f")
        add(w:sub(1, -4) .. "fe")
    elseif len >= 4 and w:sub(-2) == "es" then
        local c1 = w:sub(-3, -3)
        local c2 = w:sub(-4, -3)
        if c1 == "s" or c1 == "x" or c1 == "z" or c1 == "o" or c2 == "ch" or c2 == "sh" then
            add(w:sub(1, -3))
        end
        add(w:sub(1, -2))
    elseif len >= 4 and w:sub(-1) == "s" then
        local last2 = w:sub(-2)
        if last2 ~= "ss" and last2 ~= "us" and last2 ~= "is" then
            add(w:sub(1, -2))
        end
    end

    if len >= 5 and w:sub(-3) == "ied" then
        add(w:sub(1, -4) .. "y")
    elseif len >= 5 and w:sub(-2) == "ed" then
        local stem = w:sub(1, -3)
        if #stem >= 3 and stem:sub(-1) == stem:sub(-2, -2) and not isAsciiVowel(stem:sub(-1)) then
            add(stem:sub(1, -2))
        end
        add(stem)
        add(stem .. "e")
    end

    if len >= 6 and w:sub(-3) == "ing" then
        local stem = w:sub(1, -4)
        if #stem >= 3 and stem:sub(-1) == stem:sub(-2, -2) and not isAsciiVowel(stem:sub(-1)) then
            add(stem:sub(1, -2))
        end
        add(stem)
        add(stem .. "e")
    end

    if len >= 6 and w:sub(-4) == "iest" then
        add(w:sub(1, -5) .. "y")
    elseif len >= 5 and w:sub(-3) == "ier" then
        add(w:sub(1, -4) .. "y")
    elseif len >= 6 and w:sub(-3) == "est" then
        local stem = w:sub(1, -4)
        if #stem >= 3 and stem:sub(-1) == stem:sub(-2, -2) and not isAsciiVowel(stem:sub(-1)) then
            add(stem:sub(1, -2))
        end
        add(stem)
        add(stem .. "e")
    elseif len >= 5 and w:sub(-2) == "er" then
        local stem = w:sub(1, -3)
        if #stem >= 3 and stem:sub(-1) == stem:sub(-2, -2) and not isAsciiVowel(stem:sub(-1)) then
            add(stem:sub(1, -2))
        end
        add(stem)
    end

    return out
end

function Converter:buildQueryWords(text, opts)
    opts = opts or {}
    if type(text) ~= "string" then
        return {}
    end
    local trimmed = text:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return {}
    end

    local words = { trimmed }
    local cands = self:lookupCandidates(trimmed, opts)
    if cands then
        for i = 1, #cands do
            words[#words + 1] = cands[i]
        end
    elseif opts.english_stem ~= false then
        local en_cands = Converter.englishCandidates(trimmed)
        for i = 1, #en_cands do
            words[#words + 1] = en_cands[i]
        end
    end
    return words
end

function Converter:convertText(text, target)
    if type(text) ~= "string" or text == "" then
        return text
    end
    if target ~= "trad" and target ~= "simp" then
        return text
    end
    local tables = self:ensureLoaded()
    local chars = splitUtf8(text)
    if target == "trad" then
        return convertGreedy(chars, tables.s2t_phrase, tables.s2t_char, tables.max_s2t_len)
    end
    return convertGreedy(chars, tables.t2s_phrase, tables.t2s_char, tables.max_t2s_len)
end

function Converter:convertHtmlText(html, target)
    if type(html) ~= "string" or html == "" then
        return html
    end
    if target ~= "trad" and target ~= "simp" then
        return html
    end
    local out = {}
    local pos = 1
    local len = #html
    while pos <= len do
        local lt = html:find("<", pos, true)
        if not lt then
            local tail = html:sub(pos)
            out[#out + 1] = self:convertText(tail, target)
            break
        end
        if lt > pos then
            out[#out + 1] = self:convertText(html:sub(pos, lt - 1), target)
        end
        local gt = html:find(">", lt + 1, true)
        if not gt then
            out[#out + 1] = html:sub(lt)
            break
        end
        out[#out + 1] = html:sub(lt, gt)
        pos = gt + 1
    end
    return table.concat(out)
end

return Converter
