-- Small deterministic JSON encoder with an explicit null sentinel.
-- (luci.jsonc cannot emit null values.)

local M = {}

M.null = setmetatable({}, { __tostring = function() return "null" end })

local format, concat, floor = string.format, table.concat, math.floor

local function enc_string(s)
	return '"' .. s:gsub('[%c"\\]', function(c)
		if c == '"' then return '\\"' end
		if c == "\\" then return "\\\\" end
		if c == "\n" then return "\\n" end
		if c == "\t" then return "\\t" end
		return format("\\u%04x", c:byte())
	end) .. '"'
end

local function enc_number(n)
	if n ~= n or n == math.huge or n == -math.huge then return "null" end
	if n == floor(n) and n >= -2^53 and n <= 2^53 then
		return format("%d", n)
	end
	return format("%.14g", n)
end

local function is_array(t)
	if t[1] ~= nil then return true end
	local mt = getmetatable(t)
	return mt ~= nil and mt.__array == true
end

local encode

local function enc_table(t, out)
	if is_array(t) then
		local n = t.n or #t
		out[#out + 1] = "["
		for i = 1, n do
			if i > 1 then out[#out + 1] = "," end
			encode(t[i], out)
		end
		out[#out + 1] = "]"
	else
		local keys = {}
		for k, v in pairs(t) do
			if type(k) == "string" then keys[#keys + 1] = k end
		end
		table.sort(keys)
		out[#out + 1] = "{"
		for i, k in ipairs(keys) do
			if i > 1 then out[#out + 1] = "," end
			out[#out + 1] = enc_string(k)
			out[#out + 1] = ":"
			encode(t[k], out)
		end
		out[#out + 1] = "}"
	end
end

encode = function(v, out)
	local tv = type(v)
	if v == nil or v == M.null then
		out[#out + 1] = "null"
	elseif tv == "boolean" then
		out[#out + 1] = v and "true" or "false"
	elseif tv == "number" then
		out[#out + 1] = enc_number(v)
	elseif tv == "string" then
		out[#out + 1] = enc_string(v)
	elseif tv == "table" then
		enc_table(v, out)
	else
		error("cannot encode " .. tv)
	end
end

function M.encode(v)
	local out = {}
	encode(v, out)
	return concat(out)
end

return M
