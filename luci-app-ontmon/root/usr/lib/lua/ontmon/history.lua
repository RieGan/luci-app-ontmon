-- Bounded in-memory ring of poll samples:
-- {ts, rx_dbm, tx_dbm, temp_c, bias_ma, voltage_mv}

local json = require "ontmon.json"

local M = {}

local SLOTS = 6
local POINT_MT = { __array = true }

local History = {}
History.__index = History

function M.new(max_points, max_age_s)
	return setmetatable({ max_points = max_points, max_age = max_age_s, list = {} }, History)
end

local function mkpoint(src)
	local p = setmetatable({ n = SLOTS }, POINT_MT)
	for i = 1, SLOTS do
		local v = src[i]
		if type(v) ~= "number" then v = json.null end
		p[i] = v
	end
	return p
end

function History:push(p)
	local l = self.list
	l[#l + 1] = mkpoint(p)
	local excess = #l - self.max_points
	if excess > 0 then
		for _ = 1, excess do table.remove(l, 1) end
	end
end

function History:trim(now)
	local l, cutoff = self.list, now - self.max_age
	local keep = {}
	for _, p in ipairs(l) do
		if p[1] >= cutoff then keep[#keep + 1] = p end
	end
	self.list = keep
end

-- A parsed JSON array may contain nil holes (null), so validate by keys:
-- only integer keys 1..6 and a numeric timestamp.
local function valid(p)
	if type(p) ~= "table" or type(p[1]) ~= "number" then return false end
	for k in pairs(p) do
		if type(k) ~= "number" or k < 1 or k > SLOTS or k ~= math.floor(k) then
			if k ~= "n" then return false end
		end
	end
	return true
end

function History:load(points)
	self.list = {}
	if type(points) ~= "table" then return end
	for _, p in ipairs(points) do
		if valid(p) then self:push(p) end
	end
	self:trim(os.time())
end

function History:points()
	return setmetatable(self.list, POINT_MT)
end

return M
