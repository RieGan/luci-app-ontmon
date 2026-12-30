// Bounded in-memory list of poll samples:
// [ts, rx_dbm, tx_dbm, temp_c, bias_ma, voltage_mv]

'use strict';

const SLOTS = 6;

function is_num(v) {
	return type(v) == 'int' || type(v) == 'double';
}

const History = {
	push: function(src) {
		let p = [];

		for (let i = 0; i < SLOTS; i++)
			push(p, is_num(src[i]) ? src[i] : null);

		push(this.list, p);

		while (length(this.list) > this.max_points)
			shift(this.list);
	},

	trim: function(now) {
		let cutoff = now - this.max_age;

		this.list = filter(this.list, p => p[0] >= cutoff);
	},

	load: function(points) {
		this.list = [];

		if (type(points) != 'array')
			return;

		for (let p in points)
			if (type(p) == 'array' && length(p) <= SLOTS && is_num(p[0]))
				this.push(p);

		this.trim(time());
	},

	points: function() {
		return this.list;
	}
};

export function create(max_points, max_age) {
	return proto({ max_points, max_age, list: [] }, History);
};
