-- Edge-triggered alarm state for link status and low RX power.

local M = {}

local HYSTERESIS = 0.5

local Alarm = {}
Alarm.__index = Alarm

function M.new(rx_warn)
	return setmetatable({ rx_warn = rx_warn, rx_low = false, link_down = false }, Alarm)
end

function Alarm:update(optic)
	local ev = {}
	local link = optic.link or "unknown"
	if link ~= "ok" then
		if not self.link_down then
			self.link_down = true
			ev[#ev + 1] = { prio = "err", msg = "Optical link down (LinkStatus " .. link .. ")" }
		end
		return ev
	end
	if self.link_down then
		self.link_down = false
		ev[#ev + 1] = { prio = "notice", msg = "Optical link up" }
	end
	local rx = optic.rx_power_dbm
	if rx ~= nil then
		if not self.rx_low and rx < self.rx_warn then
			self.rx_low = true
			ev[#ev + 1] = { prio = "warning",
				msg = string.format("RX power low: %.2f dBm (threshold %.2f dBm)", rx, self.rx_warn) }
		elseif self.rx_low and rx >= self.rx_warn + HYSTERESIS then
			self.rx_low = false
			ev[#ev + 1] = { prio = "notice", msg = string.format("RX power back to normal: %.2f dBm", rx) }
		end
	end
	return ev
end

function Alarm:state()
	return { rx_low = self.rx_low, link_down = self.link_down }
end

return M
