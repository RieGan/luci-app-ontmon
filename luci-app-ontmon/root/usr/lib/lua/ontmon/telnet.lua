-- Minimal telnet option negotiation filter (RFC 854/855), Lua 5.1.
-- Refuses every option we are asked to enable; accepts the server's
-- ECHO and SUPPRESS-GO-AHEAD; strips sub-negotiation, CR and BEL.

local M = {}

local IAC, DONT, DO, WONT, WILL, SB, SE = 255, 254, 253, 252, 251, 250, 240
M.IAC, M.DONT, M.DO, M.WONT, M.WILL, M.SB, M.SE = IAC, DONT, DO, WONT, WILL, SB, SE

local char, byte, concat = string.char, string.byte, table.concat

-- States: "data", "iac", "opt" (expecting option byte after DO/DONT/WILL/WONT),
-- "sb" (inside sub-negotiation), "sb_iac" (IAC seen inside sub-negotiation)
local Filter = {}
Filter.__index = Filter

function M.new_filter()
	return setmetatable({ st = "data", verb = nil }, Filter)
end

function Filter:feed(chunk)
	local text, reply = {}, {}
	local st, verb = self.st, self.verb
	for i = 1, #chunk do
		local b = byte(chunk, i)
		if st == "data" then
			if b == IAC then
				st = "iac"
			elseif b ~= 13 and b ~= 7 then
				text[#text + 1] = char(b)
			end
		elseif st == "iac" then
			if b == IAC then
				text[#text + 1] = char(IAC)
				st = "data"
			elseif b == DO or b == DONT or b == WILL or b == WONT then
				verb = b
				st = "opt"
			elseif b == SB then
				st = "sb"
			else
				st = "data" -- NOP, GA, etc.
			end
		elseif st == "opt" then
			if verb == DO then
				reply[#reply + 1] = char(IAC, WONT, b)
			elseif verb == WILL then
				if b == 1 or b == 3 then
					reply[#reply + 1] = char(IAC, DO, b)
				else
					reply[#reply + 1] = char(IAC, DONT, b)
				end
			end
			verb = nil
			st = "data"
		elseif st == "sb" then
			if b == IAC then
				st = "sb_iac"
			end
		elseif st == "sb_iac" then
			if b == SE then
				st = "data"
			else
				st = "sb"
			end
		end
	end
	self.st, self.verb = st, verb
	return concat(text), concat(reply)
end

return M
