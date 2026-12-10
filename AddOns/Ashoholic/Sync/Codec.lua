-- A small data-only format for trusted account snapshots. It never evaluates
-- Lua received from another player or a shared theme string.
local addonName = ...
local addon = _G[addonName]
addon.Sync = addon.Sync or {}
local Codec = {}
addon.Sync.Codec = Codec

local MAX_BYTES = 262144
local MAX_ENTRIES = 50000
local MAX_DEPTH = 16
local LEGACY_BATCH_BYTES = 2097152
local MAX_BATCH_BYTES = 4194304
local MAX_BATCH_ENTRIES = 400000
local COMPRESSION_BLOCK_BYTES = 8192

local function AddPart(parts, budget, part)
    budget.bytes = budget.bytes + #part
    if budget.bytes > budget.maxBytes then error("Ashoholic account snapshot is too large to synchronize.") end
    parts[#parts + 1] = part
end

local function EncodeValue(value, parts, stack, depth, budget)
    if depth > MAX_DEPTH then error("Ashoholic sync data is nested too deeply.") end
    local kind = type(value)
    if kind == "string" then
        AddPart(parts, budget, "S" .. #value .. ":" .. value)
    elseif kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            error("Ashoholic cannot encode a non-finite number.")
        end
        AddPart(parts, budget, "N" .. string.format("%.17g", value) .. ";")
    elseif kind == "boolean" then
        AddPart(parts, budget, value and "B1" or "B0")
    elseif kind == "table" then
        if stack[value] then error("Ashoholic cannot encode a cyclic table.") end
        stack[value] = true
        local count = 0
        for key in pairs(value) do
            if type(key) ~= "string" and type(key) ~= "number" then
                error("Ashoholic cannot encode this table key.")
            end
            count = count + 1
        end
        budget.count = budget.count + count
        if budget.count > budget.limit then error("Ashoholic sync data has too many entries.") end
        AddPart(parts, budget, "T" .. count .. ":")
        for key, child in pairs(value) do
            EncodeValue(key, parts, stack, depth + 1, budget)
            EncodeValue(child, parts, stack, depth + 1, budget)
        end
        stack[value] = nil
    else
        error("Ashoholic cannot encode sync value of type " .. kind .. ".")
    end
end

local function EncodeRaw(packet, maxBytes, maxEntries)
    local parts = { "ASH1" }
    local budget = { count = 0, limit = maxEntries or MAX_ENTRIES, bytes = 4, maxBytes = maxBytes or MAX_BYTES }
    EncodeValue(packet, parts, {}, 0, budget)
    local raw = table.concat(parts)
    if #raw > (maxBytes or MAX_BYTES) then error("Ashoholic account snapshot is too large to synchronize.") end
    return raw, budget.count
end

-- Theme strings use hexadecimal text; account sync uses the wire format below.
function Codec.Encode(packet)
    return (string.gsub(EncodeRaw(packet), ".", function(character)
        return string.format("%02x", string.byte(character))
    end))
end

-- In-game messages use a compact "wire" text instead of hexadecimal, which
-- doubled every byte and made large accounts slow to send. Ordinary printable
-- characters are sent as-is. "~", "|" (WoW's chat escape character) and any
-- non-printable byte become "~" plus two hexadecimal digits, e.g. "|" -> "~7c".
-- A literal "~" is always escaped, so every "~" on the wire starts an escape.
function Codec.EncodeWire(packet)
    return (string.gsub(EncodeRaw(packet), "[^\32-\123\125]", function(character)
        return string.format("~%02x", string.byte(character))
    end))
end

-- Only negotiated account transfers may use the larger bounds. Theme and
-- item-group sharing retain the original independent codec limits.
function Codec.EncodeTransferWire(packet)
    local raw, entries = EncodeRaw(packet, MAX_BATCH_BYTES, MAX_BATCH_ENTRIES)
    local wire = string.gsub(raw, "[^\32-\123\125]", function(character)
        return string.format("~%02x", string.byte(character))
    end)
    return wire, #raw > MAX_BYTES or entries > MAX_ENTRIES, #raw > LEGACY_BATCH_BYTES, raw
end

local function ReadCount(raw, position, terminator)
    local ending = string.find(raw, terminator, position, true)
    if not ending or ending - position > 8 then error("Ashoholic received an invalid sync length.") end
    local text = string.sub(raw, position, ending - 1)
    if not string.match(text, "^%d+$") then error("Ashoholic received an invalid sync length.") end
    return tonumber(text), ending + 1
end

local function DecodeValue(raw, position, depth, budget)
    if depth > MAX_DEPTH or position > #raw then error("Ashoholic received incomplete sync data.") end
    local kind = string.sub(raw, position, position)
    position = position + 1
    if kind == "S" then
        local length
        length, position = ReadCount(raw, position, ":")
        if length > budget.maxBytes or position + length - 1 > #raw then
            error("Ashoholic received an invalid sync string.")
        end
        return string.sub(raw, position, position + length - 1), position + length
    elseif kind == "N" then
        local ending = string.find(raw, ";", position, true)
        if not ending or ending - position > 32 then error("Ashoholic received an invalid sync number.") end
        local value = tonumber(string.sub(raw, position, ending - 1))
        if not value or value ~= value or value == math.huge or value == -math.huge then
            error("Ashoholic received an invalid sync number.")
        end
        return value, ending + 1
    elseif kind == "B" then
        local value = string.sub(raw, position, position)
        if value ~= "0" and value ~= "1" then error("Ashoholic received an invalid sync boolean.") end
        return value == "1", position + 1
    elseif kind == "T" then
        local count
        count, position = ReadCount(raw, position, ":")
        budget.count = budget.count + count
        if budget.count > budget.limit then error("Ashoholic received too many sync entries.") end
        local result = {}
        for _ = 1, count do
            local key, value
            key, position = DecodeValue(raw, position, depth + 1, budget)
            if (type(key) ~= "number" and type(key) ~= "string") or result[key] ~= nil then
                error("Ashoholic received an invalid or duplicate sync key.")
            end
            value, position = DecodeValue(raw, position, depth + 1, budget)
            result[key] = value
        end
        return result, position
    end
    error("Ashoholic received an unknown sync value.")
end

local function DecodeRaw(raw, maxBytes, maxEntries)
    if string.sub(raw, 1, 4) ~= "ASH1" then error("Ashoholic received an unsupported sync format.") end
    local value, position = DecodeValue(raw, 5, 0, {
        count = 0, limit = maxEntries or MAX_ENTRIES, maxBytes = maxBytes or MAX_BYTES,
    })
    if position ~= #raw + 1 or type(value) ~= "table" then
        error("Ashoholic received trailing or invalid sync data.")
    end
    return value
end

function Codec.Decode(encoded)
    if type(encoded) ~= "string" or #encoded == 0 or #encoded > MAX_BYTES * 2
        or #encoded % 2 ~= 0 or string.find(encoded, "[^%x]") then
        error("Ashoholic received an invalid encoded snapshot.")
    end
    local raw = string.gsub(encoded, "%x%x", function(pair)
        return string.char(tonumber(pair, 16))
    end)
    return DecodeRaw(raw)
end

-- Reverses Codec.EncodeWire. Unescaped bytes must be printable, and every "~"
-- must be followed by exactly two hexadecimal digits.
local function DecodeWire(wire, maxBytes, maxEntries)
    if type(wire) ~= "string" or #wire == 0 or #wire > maxBytes * 3
        or string.find(wire, "[^\32-\123\125~]") then
        error("Ashoholic received an invalid encoded snapshot.")
    end
    if string.find((string.gsub(wire, "~%x%x", "")), "~", 1, true) then
        error("Ashoholic received a broken escape in a snapshot.")
    end
    local raw = string.gsub(wire, "~(%x%x)", function(pair)
        return string.char(tonumber(pair, 16))
    end)
    if #raw > maxBytes then error("Ashoholic received an account snapshot that is too large.") end
    return DecodeRaw(raw, maxBytes, maxEntries)
end

function Codec.DecodeWire(wire)
    return DecodeWire(wire, MAX_BYTES, MAX_ENTRIES)
end

function Codec.DecodeTransferWire(wire)
    return DecodeWire(wire, MAX_BATCH_BYTES, MAX_BATCH_ENTRIES)
end

-- Work on one small block at a time so the transport can yield between frames.
function Codec.StartCompression(raw)
    if type(raw) ~= "string" or #raw == 0 or #raw > MAX_BATCH_BYTES then
        error("Ashoholic cannot compress an invalid sync snapshot.")
    end
    if not addon.Sync.Deflate then error("Ashoholic's bounded compression library is unavailable.") end
    return { raw = raw, position = 1, parts = { "ASZ1" } }
end

function Codec.CompressStep(state)
    local raw = string.sub(state.raw, state.position, state.position + COMPRESSION_BLOCK_BYTES - 1)
    local compressed = addon.Sync.Deflate:CompressDeflate(raw, { level = 1 })
    local encoded = addon.Sync.Deflate:EncodeForPrint(compressed)
    state.parts[#state.parts + 1] = #raw .. ":" .. #encoded .. ":" .. encoded
    state.position = state.position + #raw
    if state.position > #state.raw then return true, table.concat(state.parts) end
    return false
end

function Codec.StartDecompression(wire)
    if type(wire) ~= "string" or #wire > MAX_BATCH_BYTES * 3 or string.sub(wire, 1, 4) ~= "ASZ1" then
        error("Ashoholic received an invalid compressed snapshot.")
    end
    if not addon.Sync.Deflate then error("Ashoholic's bounded compression library is unavailable.") end
    return { wire = wire, position = 5, bytes = 0, parts = {} }
end

function Codec.DecompressStep(state)
    if state.position > #state.wire then error("Ashoholic received an empty compressed snapshot.") end
    local rawLength, encodedLength
    rawLength, state.position = ReadCount(state.wire, state.position, ":")
    encodedLength, state.position = ReadCount(state.wire, state.position, ":")
    if rawLength < 1 or rawLength > COMPRESSION_BLOCK_BYTES
        or state.bytes + rawLength > MAX_BATCH_BYTES
        or encodedLength < 1 or encodedLength > COMPRESSION_BLOCK_BYTES * 2
        or state.position + encodedLength - 1 > #state.wire then
        error("Ashoholic received an invalid compressed block length.")
    end
    local encoded = string.sub(state.wire, state.position, state.position + encodedLength - 1)
    if not string.match(encoded, "^[a-zA-Z0-9()]+$") then
        error("Ashoholic received invalid compressed block text.")
    end
    local compressed = addon.Sync.Deflate:DecodeForPrint(encoded)
    if not compressed then error("Ashoholic received invalid compressed block text.") end
    local raw, remaining = addon.Sync.Deflate:DecompressDeflateBounded(compressed, rawLength)
    if not raw or remaining ~= 0 or #raw ~= rawLength then
        error("Ashoholic received an invalid or oversized compressed block.")
    end
    state.parts[#state.parts + 1] = raw
    state.bytes = state.bytes + #raw
    state.position = state.position + encodedLength
    if state.position > #state.wire then
        return true, DecodeRaw(table.concat(state.parts), MAX_BATCH_BYTES, MAX_BATCH_ENTRIES)
    end
    return false
end

-- Longest wire text a valid snapshot can produce (every byte escaped).
Codec.MAX_WIRE_BYTES = MAX_BYTES * 3
Codec.MAX_BATCH_WIRE_BYTES = MAX_BATCH_BYTES * 3
