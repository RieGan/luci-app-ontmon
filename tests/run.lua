-- Unit tests for the pure Lua modules. Run from the repo root:
--   lua5.1 tests/run.lua
package.path = "luci-app-ontmon/root/usr/lib/lua/?.lua;" .. package.path

local telnet = require "ontmon.telnet"
local parse = require "ontmon.parse"
local json = require "ontmon.json"
local alarm = require "ontmon.alarm"
local history = require "ontmon.history"

local failures, count = 0, 0

local function repr(v)
	if type(v) == "string" then return string.format("%q", v) end
	if type(v) == "table" then
		local ok, s = pcall(json.encode, v)
		return ok and s or tostring(v)
	end
	return tostring(v)
end

local function eq(a, b, what)
	if a ~= b then
		error(string.format("%sexpected %s, got %s", what and (what .. ": ") or "", repr(b), repr(a)), 2)
	end
end

local function test(name, fn)
	count = count + 1
	local ok, err = pcall(fn)
	if ok then
		io.write("ok   ", name, "\n")
	else
		failures = failures + 1
		io.write("FAIL ", name, "\n     ", tostring(err), "\n")
	end
end

local function fixture(name)
	local f = assert(io.open("tests/fixtures/" .. name, "rb"))
	local d = f:read("*a")
	f:close()
	return d
end

local C = string.char

-- telnet ------------------------------------------------------------------

test("telnet: WILL ECHO/SGA accepted, other WILL refused, DO refused", function()
	local f = telnet.new_filter()
	local text, reply = f:feed(C(255, 251, 1, 255, 251, 3, 255, 251, 5, 255, 253, 24) .. "Login:")
	eq(text, "Login:")
	eq(reply, C(255, 253, 1, 255, 253, 3, 255, 254, 5, 255, 252, 24))
end)

test("telnet: DONT/WONT produce no reply", function()
	local text, reply = telnet.new_filter():feed(C(255, 254, 1, 255, 252, 3) .. "x")
	eq(text, "x")
	eq(reply, "")
end)

test("telnet: IAC sequence split across feeds", function()
	local f = telnet.new_filter()
	local t1, r1 = f:feed("ab" .. C(255))
	local t2, r2 = f:feed(C(253))
	local t3, r3 = f:feed(C(31) .. "cd")
	eq(t1 .. t2 .. t3, "abcd")
	eq(r1 .. r2, "")
	eq(r3, C(255, 252, 31))
end)

test("telnet: SB...SE removed, also when split", function()
	local f = telnet.new_filter()
	local t1 = f:feed("a" .. C(255, 250, 24, 1, 2))
	local t2 = f:feed(C(255))
	local t3, r = f:feed(C(240) .. "b")
	eq(t1 .. t2 .. t3, "ab")
	eq(r, "")
end)

test("telnet: IAC IAC is a literal 255", function()
	eq((telnet.new_filter():feed("a" .. C(255, 255) .. "b")), "a" .. C(255) .. "b")
end)

test("telnet: CR and BEL stripped", function()
	eq((telnet.new_filter():feed("display optic\7\r\nWAP>")), "display optic\nWAP>")
end)

-- parse -------------------------------------------------------------------

test("parse.optic: ok fixture", function()
	local o = parse.optic(fixture("optic_ok.txt"))
	eq(o.link, "ok")
	eq(o.rx_power_dbm, -21.37)
	eq(o.tx_power_dbm, 2.29)
	eq(o.voltage_mv, 3307)
	eq(o.bias_ma, 11)
	eq(o.temperature_c, 62)
	eq(o.vendor_name, "HUAWEI")
	eq(o.vendor_pn, "HW-BOB-0007")
	eq(o.vendor_sn, "0000U0000000T")
	eq(o.date_code, "161031")
end)

test("parse.optic: filtered telnet text (no CR) parses the same", function()
	local text = telnet.new_filter():feed(fixture("optic_ok.txt"))
	eq(parse.optic(text).rx_power_dbm, -21.37)
end)

test("parse.optic: nok fixture", function()
	local o = parse.optic(fixture("optic_nok.txt"))
	eq(o.link, "nok")
	eq(o.rx_power_dbm, nil)
	eq(o.tx_power_dbm, nil)
	eq(o.bias_ma, nil)
	eq(o.temperature_c, 61)
end)

test("parse.optic: garbage", function()
	eq(parse.optic("Unknown command.\r\nWAP>"), nil)
	eq(parse.optic(""), nil)
	eq(parse.optic(nil), nil)
end)

test("parse.version/sn/access_mode", function()
	local v = parse.version(fixture("version.txt"))
	eq(v.hardware, "A65.A")
	eq(v.software, "V3R017C10S150")
	eq(parse.sn(fixture("sn.txt")), "485754430000ABCD")
	eq(parse.access_mode(fixture("access_mode.txt")), "gpon")
end)

test("parse.conf: defaults", function()
	local c = parse.conf("")
	eq(c.host, "192.168.100.1")
	eq(c.port, 23)
	eq(c.username, "root")
	eq(c.password, "admin")
	eq(c.interval, 60)
	eq(c.rx_warn, -25)
	eq(c.history_hours, 24)
end)

test("parse.conf: values, clamps and invalid fallbacks", function()
	local c = parse.conf("host=10.0.0.1\nport=2323\nusername=admin\npassword=p=w d\ninterval=90\nrx_warn=-27.5\nhistory_hours=48\n")
	eq(c.host, "10.0.0.1")
	eq(c.port, 2323)
	eq(c.username, "admin")
	eq(c.password, "p=w d")
	eq(c.interval, 90)
	eq(c.rx_warn, -27.5)
	eq(c.history_hours, 48)
	eq(parse.conf("interval=5").interval, 10)
	eq(parse.conf("interval=999").interval, 240)
	eq(parse.conf("interval=1.5").interval, 60)
	eq(parse.conf("port=0").port, 23)
	eq(parse.conf("port=70000").port, 23)
	eq(parse.conf("port=abc").port, 23)
	eq(parse.conf("rx_warn=abc").rx_warn, -25)
	eq(parse.conf("rx_warn=-99").rx_warn, -40)
	eq(parse.conf("rx_warn=5").rx_warn, 0)
	eq(parse.conf("history_hours=100").history_hours, 72)
	eq(parse.conf("host=\nusername=").host, "192.168.100.1")
	eq(parse.conf("password=").password, "")
end)

-- json --------------------------------------------------------------------

test("json: scalars and null", function()
	eq(json.encode(nil), "null")
	eq(json.encode(json.null), "null")
	eq(json.encode(true), "true")
	eq(json.encode(false), "false")
	eq(json.encode(42), "42")
	eq(json.encode(-21.37), "-21.37")
	eq(json.encode(2.29), "2.29")
	eq(json.encode(1735000000), "1735000000")
	eq(json.encode(0 / 0), "null")
	eq(json.encode(math.huge), "null")
end)

test("json: string escapes", function()
	eq(json.encode('a"b\\c\n\t\1'), '"a\\"b\\\\c\\n\\t\\u0001"')
end)

test("json: nested, sorted keys, null members", function()
	eq(json.encode({ b = 1, a = { 1, 2 }, c = json.null, d = {} }), '{"a":[1,2],"b":1,"c":null,"d":{}}')
end)

test("json: n-sized array with null slots", function()
	local t = setmetatable({ n = 6, 1, nil, 3 }, { __array = true })
	eq(json.encode(t), "[1,null,3,null,null,null]")
	eq(json.encode(setmetatable({}, { __array = true })), "[]")
end)

-- alarm -------------------------------------------------------------------

local function events(a, o)
	local out = {}
	for _, e in ipairs(a:update(o)) do out[#out + 1] = e.prio .. ":" .. e.msg end
	return table.concat(out, "|")
end

test("alarm: RX low with hysteresis", function()
	local a = alarm.new(-25)
	eq(events(a, { link = "ok", rx_power_dbm = -21 }), "")
	eq(events(a, { link = "ok", rx_power_dbm = -25.6 }), "warning:RX power low: -25.60 dBm (threshold -25.00 dBm)")
	eq(a:state().rx_low, true)
	eq(events(a, { link = "ok", rx_power_dbm = -25.6 }), "")
	eq(events(a, { link = "ok", rx_power_dbm = -24.6 }), "")
	eq(events(a, { link = "ok", rx_power_dbm = -24.2 }), "notice:RX power back to normal: -24.20 dBm")
	eq(a:state().rx_low, false)
end)

test("alarm: link down/up", function()
	local a = alarm.new(-25)
	eq(events(a, { link = "nok" }), "err:Optical link down (LinkStatus nok)")
	eq(a:state().link_down, true)
	eq(events(a, { link = "nok" }), "")
	eq(events(a, { link = "ok", rx_power_dbm = -21 }), "notice:Optical link up")
	eq(a:state().link_down, false)
end)

-- history -----------------------------------------------------------------

test("history: max_points drops oldest", function()
	local h = history.new(3, 3600)
	for i = 1, 5 do h:push({ 1000 + i, -21 }) end
	local p = h:points()
	eq(#p, 3)
	eq(p[1][1], 1003)
	eq(json.encode(p[3]), "[1005,-21,null,null,null,null]")
end)

test("history: trim by age", function()
	local h = history.new(10, 100)
	h:push({ 800 }); h:push({ 950 }); h:push({ 1000 })
	h:trim(1000)
	eq(#h:points(), 2)
	eq(h:points()[1][1], 950)
end)

test("history: load filters malformed entries", function()
	local now = os.time()
	local h = history.new(10, 3600)
	h:load({
		{ now - 10, -21, 2.3, 62, 11, 3307 },
		{ now - 5, nil, nil, 61, nil, 3300 },
		"junk",
		{ "ts", 1, 2, 3, 4, 5 },
		{ now, 1, 2, 3, 4, 5, 6 },
		{ now - 7200, 1, 2, 3, 4, 5 },
	})
	local p = h:points()
	eq(#p, 2)
	eq(json.encode(p[2]), string.format("[%d,null,null,61,null,3300]", now - 5))
	eq(json.encode(history.new(1, 1):points()), "[]")
end)

io.write(string.format("\n%d tests, %d failed\n", count, failures))
os.exit(failures == 0 and 0 or 1)
