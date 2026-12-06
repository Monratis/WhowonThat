-- Visual snapshot of a simulated client: resolves anchors and returns the visible drawing items (rectangles,
-- gradients, texts) of one frame tree in draw order. tools/render_gif.py turns a list of snapshots into pictures.
-- Layout is approximate (text width is estimated, art files are placeholders): it is for judging motion, color and
-- composition, not for pixel checks.
local Snapshot = {}

local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local HFRAC = { LEFT = 0, CENTER = 0.5, RIGHT = 1 }
local VFRAC = { TOP = 0, CENTER = 0.5, BOTTOM = 1 }

local function sides(point)
    local h = point:find("LEFT") and "LEFT" or point:find("RIGHT") and "RIGHT" or "CENTER"
    local v = point:find("TOP") and "TOP" or point:find("BOTTOM") and "BOTTOM" or "CENTER"
    return h, v
end

local function plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  "):gsub("|H.-|h", ""):gsub("|h", ""))
end

local function textSize(f)
    return f._font and f._font[2] or 12
end

local function ownSize(f)
    local w, h = f._w, f._h
    if f._kind == "FontString" then
        if not w or w <= 0 then w = #plain(f._text) * textSize(f) * 0.52 end
        if not h or h <= 0 then h = textSize(f) * 1.3 end
    end
    return w or 0, h or 0
end

-- Screen rectangle {left, top, width, height} (y grows downwards); cached per snapshot.
local function rect(f, cache, root)
    if cache[f] then return cache[f] end
    local points = f._points
    if f._allpoints then
        local rel = f._allpoints ~= true and f._allpoints or f._parent
        points = { { "TOPLEFT", rel, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0 } }
    end
    local w, h = ownSize(f)
    if f == root._ui or not f._parent and #points == 0 then
        cache[f] = { 0, 0, w, h }
        return cache[f]
    end
    local l, r, cx, t, b, cy
    for _, p in ipairs(points) do
        local rel = p[2] or f._parent
        local rr = rect(rel, cache, root)
        local rh, rv = sides(p[3])
        local ax = rr[1] + rr[3] * HFRAC[rh] + p[4]
        local ay = rr[2] + rr[4] * VFRAC[rv] - p[5]
        local sh, sv = sides(p[1])
        if sh == "LEFT" then l = ax elseif sh == "RIGHT" then r = ax else cx = ax end
        if sv == "TOP" then t = ay elseif sv == "BOTTOM" then b = ay else cy = ay end
    end
    if l and r then w = r - l end
    if t and b then h = b - t end
    local left = l or (r and r - w) or (cx and cx - w / 2) or 0
    local top = t or (b and b - h) or (cy and cy - h / 2) or 0
    cache[f] = { left, top, w, h }
    return cache[f]
end

local function intersect(a, b)
    if not a then return b end
    if not b then return a end
    local l, t = math.max(a[1], b[1]), math.max(a[2], b[2])
    local r, bt = math.min(a[1] + a[3], b[1] + b[3]), math.min(a[2] + a[4], b[2] + b[4])
    return { l, t, math.max(0, r - l), math.max(0, bt - t) }
end

local function region(f, rc, alpha, clip, out)
    local item = { x = rc[1], y = rc[2], w = rc[3], h = rc[4], a = alpha, clip = clip, blend = f._blend }
    if f._kind == "FontString" then
        if f._text == "" then return end
        item.kind = "text"
        item.text = f._text
        item.size = textSize(f)
        item.flags = f._font and f._font[3] or ""
        item.color = f._tcolor or { 1, 0.82, 0, 1 }
        item.justify = f._justify or "CENTER"
    else
        item.kind = "tex"
        item.color, item.grad, item.vcolor = f._color, f._grad, f._vcolor
        item.file = type(f._file) == "string" and f._file or (f._file and tostring(f._file)) or nil
        if not (item.color or item.grad or item.file) then return end
    end
    out[#out + 1] = item
end

local function walk(f, cache, root, parentAlpha, clip, out)
    if not f._shown then return end
    local alpha = parentAlpha * (f._alpha or 1)
    if alpha <= 0.003 then return end
    local rc = rect(f, cache, root)
    local myClip = clip
    if f._clips then myClip = intersect(clip, rc) end
    local regions, frames = {}, {}
    for i, c in ipairs(f._children) do
        if c._kind == "Texture" or c._kind == "FontString" then
            regions[#regions + 1] = { c, i }
        elseif c._kind ~= "AnimationGroup" then
            frames[#frames + 1] = { c, i }
        end
    end
    table.sort(regions, function(a, b)
        local la, lb = LAYERS[a[1]._layer or "ARTWORK"] or 3, LAYERS[b[1]._layer or "ARTWORK"] or 3
        if la ~= lb then return la < lb end
        if (a[1]._sub or 0) ~= (b[1]._sub or 0) then return (a[1]._sub or 0) < (b[1]._sub or 0) end
        return a[2] < b[2]
    end)
    table.sort(frames, function(a, b)
        if (a[1]._level or 1) ~= (b[1]._level or 1) then return (a[1]._level or 1) < (b[1]._level or 1) end
        return a[2] < b[2]
    end)
    for _, e in ipairs(regions) do
        local c = e[1]
        if c._shown then
            region(c, rect(c, cache, root), alpha * (c._alpha or 1), myClip, out)
        end
    end
    for _, e in ipairs(frames) do
        walk(e[1], cache, root, alpha, myClip, out)
    end
end

function Snapshot.take(client, frameName)
    local root = client.env[frameName]
    local out = {}
    if root and root:IsShown() then
        local cache = {}
        local top = root
        while top._parent do top = top._parent end
        local holder = { _ui = top }
        cache[top] = { 0, 0, top._w, top._h }
        walk(root, cache, holder, 1, nil, out)
        local rc = cache[root]
        return { box = rc, items = out }
    end
    return { box = { 0, 0, 0, 0 }, items = out }
end

-- minimal JSON writer (numbers, strings, booleans, arrays, objects)
local function enc(v, buf)
    local t = type(v)
    if t == "table" then
        if #v > 0 or next(v) == nil then
            buf[#buf + 1] = "["
            for i, x in ipairs(v) do
                if i > 1 then buf[#buf + 1] = "," end
                enc(x, buf)
            end
            buf[#buf + 1] = "]"
        else
            buf[#buf + 1] = "{"
            local first = true
            for k, x in pairs(v) do
                if not first then buf[#buf + 1] = "," end
                first = false
                buf[#buf + 1] = string.format("%q:", tostring(k))
                enc(x, buf)
            end
            buf[#buf + 1] = "}"
        end
    elseif t == "string" then
        buf[#buf + 1] = '"' .. v:gsub('[%c"\\]', function(c)
            return string.format("\\u%04x", c:byte())
        end) .. '"'
    elseif t == "number" then
        buf[#buf + 1] = string.format("%.3f", v)
    else
        buf[#buf + 1] = tostring(v)
    end
end

function Snapshot.json(v)
    local buf = {}
    enc(v, buf)
    return table.concat(buf)
end

return Snapshot
