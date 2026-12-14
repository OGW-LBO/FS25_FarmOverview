-- Splits long lists with entries separated by semicolons, because a text in a network event
-- can only have a limited length.

TextChunks = {}

TextChunks.SIZE = 800

local function getCutPosition(text)
    for i = TextChunks.SIZE, 1, -1 do
        if string.sub(text, i, i) == ";" then
            return i
        end
    end
    return TextChunks.SIZE
end

--- Returns at least one part, also for an empty text.
function TextChunks.split(text)
    local chunks = {}
    while #text > TextChunks.SIZE do
        local position = getCutPosition(text)
        table.insert(chunks, string.sub(text, 1, position))
        text = string.sub(text, position + 1)
    end
    table.insert(chunks, text)
    return chunks
end

--- Creates one event for each part of a text.
function TextChunks.createEvents(eventClass, text)
    local events = {}
    local chunks = TextChunks.split(text)
    for i, chunk in ipairs(chunks) do
        table.insert(events, eventClass.new(chunk, i == 1, i == #chunks))
    end
    return events
end
