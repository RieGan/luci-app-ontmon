-- Parsers for Huawei ONT (WAP> CLI) output and the daemon config file.

local M = {}

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function num(s)
	if not s then return nil end
	local tok = s:match("[-+]?%d+%.?%d*")
	return tok and tonumber(tok) or nil
end

local function str(s)
	if not s then return nil end
	s = trim(s)
	if s == "" then return nil end
	return s
end

local NUMERIC = {
	voltage_mv = "Voltage",
	bias_ma = "Bias",
	temperature_c = "Temperature",
	rx_power_dbm = "RxPower",
	tx_power_dbm = "TxPower",
}

local STRINGS = {
	vendor_name = "VendorName",
	vendor_sn = "VendorSN",
	vendor_pn = "VendorPN",
	date_code = "DateCode",
}

function M.optic(text)
	if type(text) ~= "string" then return nil end
	local kv = {}
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		local k, v = line:match("^%s*(%w+)%s*:%s*(.-)%s*$")
		if k then kv[k] = v end
	end
	if not kv.LinkStatus then return nil end
	local o = { link = kv.LinkStatus:lower() }
	for field, key in pairs(NUMERIC) do
		o[field] = num(kv[key])
	end
	for field, key in pairs(STRINGS) do
		o[field] = str(kv[key])
	end
	return o
end

function M.version(text)
	return {
		hardware = text:match("hardware version%s*=%s*(%S+)"),
		software = text:match("main software version%s*=%s*(%S+)"),
	}
end

function M.sn(text)
	return text:match("sn%s*=%s*(%x+)")
end

function M.access_mode(text)
	return text:match("access mode is%s+(%w+)")
end

local function int_in(v, lo, hi)
	local n = tonumber(v)
	if not n or n ~= math.floor(n) or n < lo or n > hi then return nil end
	return n
end

local function clamp(n, lo, hi)
	if n < lo then return lo end
	if n > hi then return hi end
	return n
end

local function clamped_int(v, lo, hi)
	local n = tonumber(v)
	if not n or n ~= math.floor(n) then return nil end
	return clamp(n, lo, hi)
end

local function clamped_num(v, lo, hi)
	local n = tonumber(v)
	if not n or n ~= n or n == math.huge or n == -math.huge then return nil end
	return clamp(n, lo, hi)
end

local function nonempty(v)
	if v and v ~= "" then return v end
	return nil
end

M.DEFAULTS = {
	host = "192.168.100.1",
	port = 23,
	username = "root",
	password = "admin",
	interval = 60,
	rx_warn = -25,
	history_hours = 24,
}

function M.conf(text)
	local raw = {}
	for line in ((text or "") .. "\n"):gmatch("([^\n]*)\n") do
		local k, v = line:match("^([%w_]+)=(.*)$")
		if k then raw[k] = v end
	end
	local d = M.DEFAULTS
	local c = {}
	c.host = nonempty(raw.host) or d.host
	c.port = int_in(raw.port, 1, 65535) or d.port
	c.username = nonempty(raw.username) or d.username
	c.password = raw.password or d.password
	c.interval = clamped_int(raw.interval, 10, 240) or d.interval
	c.rx_warn = clamped_num(raw.rx_warn, -40, 0) or d.rx_warn
	c.history_hours = clamped_int(raw.history_hours, 1, 72) or d.history_hours
	return c
end

return M
