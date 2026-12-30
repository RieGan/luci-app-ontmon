// Edge-triggered alarm state for link status and low RX power.

'use strict';

const HYSTERESIS = 0.5;

const Alarm = {
	update: function(optic) {
		let ev = [];

		if (optic.link != 'ok') {
			if (!this.link_down) {
				this.link_down = true;
				push(ev, { prio: 'err', msg: `Optical link down (LinkStatus ${optic.link})` });
			}
			return ev;
		}

		if (this.link_down) {
			this.link_down = false;
			push(ev, { prio: 'notice', msg: 'Optical link up' });
		}

		let rx = optic.rx_power_dbm;

		if (rx == null)
			return ev;

		if (!this.rx_low && rx < this.rx_warn) {
			this.rx_low = true;
			push(ev, { prio: 'warning',
				msg: sprintf('RX power low: %.2f dBm (threshold %.2f dBm)', rx, this.rx_warn) });
		}
		else if (this.rx_low && rx >= this.rx_warn + HYSTERESIS) {
			this.rx_low = false;
			push(ev, { prio: 'notice', msg: sprintf('RX power back to normal: %.2f dBm', rx) });
		}

		return ev;
	},

	state: function() {
		return { rx_low: this.rx_low, link_down: this.link_down };
	}
};

export function create(rx_warn) {
	return proto({ rx_warn, rx_low: false, link_down: false }, Alarm);
};
