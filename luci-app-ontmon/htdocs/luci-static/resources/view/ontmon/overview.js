'use strict';
'require view';
'require dom';
'require fs';
'require poll';
'require uci';
'require rpc';
'require ui';

var STATUS_FILE = '/var/run/ontmon/status.json';
var HISTORY_FILE = '/var/run/ontmon/history.json';

var COLOR_OK = '#2e9e44', COLOR_WARN = '#e69500', COLOR_BAD = '#d93025';

var callServiceList = rpc.declare({
	object: 'service',
	method: 'list',
	params: [ 'name' ],
	expect: { '': {} }
});

function readJSON(path) {
	return L.resolveDefault(fs.read(path), null).then(function(data) {
		if (!data)
			return null;
		try {
			return JSON.parse(data);
		}
		catch (e) {
			return null;
		}
	});
}

function isNum(v) {
	return typeof(v) == 'number' && isFinite(v);
}

function fmt(v, digits, unit) {
	if (!isNum(v))
		return null;
	return v.toFixed(digits) + (unit ? ' ' + unit : '');
}

function pad2(n) {
	return (n < 10 ? '0' : '') + n;
}

function hhmm(ts) {
	var d = new Date(ts * 1000);
	return pad2(d.getHours()) + ':' + pad2(d.getMinutes());
}

function valueCell(text, level) {
	if (text == null)
		return E('td', { 'class': 'td' }, '—');
	var color = { ok: COLOR_OK, warn: COLOR_WARN, bad: COLOR_BAD }[level];
	return E('td', { 'class': 'td' }, E('strong', { 'style': 'color:' + color }, text));
}

function row(label, valueTd, ref) {
	return E('tr', { 'class': 'tr' }, [
		E('td', { 'class': 'td', 'style': 'width:33%' }, label),
		valueTd,
		E('td', { 'class': 'td' }, ref || '')
	]);
}

function level(v, isBad, isWarn) {
	if (!isNum(v))
		return null;
	if (isBad(v))
		return 'bad';
	if (isWarn && isWarn(v))
		return 'warn';
	return 'ok';
}

function svgChart(points, idx, opts) {
	var X0 = 50, X1 = 790, Y0 = 10, Y1 = 170;
	var vals = [], t0 = null, t1 = null;

	for (var i = 0; i < points.length; i++) {
		var ts = points[i][0];
		if (!isNum(ts))
			continue;
		if (t0 == null || ts < t0) t0 = ts;
		if (t1 == null || ts > t1) t1 = ts;
		if (isNum(points[i][idx]))
			vals.push(points[i][idx]);
	}

	if (vals.length < 2 || t0 == null || t1 <= t0)
		return null;

	var lo = Math.min.apply(null, vals), hi = Math.max.apply(null, vals);
	if (isNum(opts.warn)) {
		lo = Math.min(lo, opts.warn);
		hi = Math.max(hi, opts.warn);
	}
	var span = hi - lo, padv = span * 0.1;
	lo -= padv; hi += padv;
	if (hi - lo < 1) {
		var mid = (hi + lo) / 2;
		lo = mid - 0.5; hi = mid + 0.5;
	}

	var sx = function(t) { return X0 + (t - t0) / (t1 - t0) * (X1 - X0); };
	var sy = function(v) { return Y1 - (v - lo) / (hi - lo) * (Y1 - Y0); };

	var svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 800 200" width="100%" style="max-width:800px;display:block">';

	for (var g = 0; g <= 4; g++) {
		var gv = lo + (hi - lo) * g / 4, gy = sy(gv).toFixed(1);
		svg += '<line x1="' + X0 + '" x2="' + X1 + '" y1="' + gy + '" y2="' + gy + '" stroke="currentColor" opacity="0.3" stroke-width="0.5"/>';
		svg += '<text x="' + (X0 - 4) + '" y="' + gy + '" font-size="10" text-anchor="end" dominant-baseline="middle" fill="currentColor" opacity="0.7">' + gv.toFixed(1) + '</text>';
	}

	var xl = [ [ t0, 'start' ], [ (t0 + t1) / 2, 'middle' ], [ t1, 'end' ] ];
	for (var k = 0; k < xl.length; k++)
		svg += '<text x="' + sx(xl[k][0]).toFixed(1) + '" y="186" font-size="10" text-anchor="' + xl[k][1] + '" fill="currentColor" opacity="0.7">' + hhmm(xl[k][0]) + '</text>';

	if (isNum(opts.warn)) {
		var wy = sy(opts.warn).toFixed(1);
		svg += '<line x1="' + X0 + '" x2="' + X1 + '" y1="' + wy + '" y2="' + wy + '" stroke="#e69500" stroke-dasharray="6,4" stroke-width="1"/>';
	}

	var seg = [];
	var flush = function() {
		if (seg.length > 1)
			svg += '<polyline fill="none" stroke="' + opts.color + '" stroke-width="1.5" points="' + seg.join(' ') + '"/>';
		else if (seg.length == 1)
			svg += '<circle r="1.5" fill="' + opts.color + '" cx="' + seg[0].split(',')[0] + '" cy="' + seg[0].split(',')[1] + '"/>';
		seg = [];
	};
	for (var j = 0; j < points.length; j++) {
		var p = points[j];
		if (isNum(p[0]) && isNum(p[idx]))
			seg.push(sx(p[0]).toFixed(1) + ',' + sy(p[idx]).toFixed(1));
		else
			flush();
	}
	flush();

	return svg + '</svg>';
}

return view.extend({
	load: function() {
		return Promise.all([
			uci.load('ontmon'),
			readJSON(STATUS_FILE),
			readJSON(HISTORY_FILE),
			L.resolveDefault(callServiceList('ontmon'), {})
		]);
	},

	renderStatus: function(data) {
		var st = data[1], svc = data[3];
		var enabled = uci.get('ontmon', 'main', 'enabled') != '0';
		var running = false;
		var inst = (svc && svc.ontmon && svc.ontmon.instances) || {};
		for (var k in inst)
			if (inst[k] && inst[k].running === true)
				running = true;

		var badge = !enabled ? [ _('Disabled'), COLOR_WARN ] : running ? [ _('Running'), COLOR_OK ] : [ _('Stopped'), COLOR_BAD ];
		var rows = [
			row(_('Service'), E('td', { 'class': 'td' }, E('strong', { 'style': 'color:' + badge[1] }, badge[0])))
		];

		if (!st) {
			rows.push(row(_('Connection'), E('td', { 'class': 'td' }, _('No data yet'))));
		}
		else {
			var conn;
			switch (st.state) {
			case 'ok': conn = E('strong', { 'style': 'color:' + COLOR_OK }, _('Connected')); break;
			case 'connecting': conn = _('Connecting…'); break;
			case 'login_failed': conn = E('strong', { 'style': 'color:' + COLOR_BAD }, _('Login failed — check username/password in Settings')); break;
			default: conn = E('strong', { 'style': 'color:' + COLOR_BAD }, _('Error: ') + (st.error || '?'));
			}
			rows.push(row(_('Connection'), E('td', { 'class': 'td' }, conn), st.host || ''));

			var now = Math.floor(Date.now() / 1000);
			if (isNum(st.updated)) {
				var age = now - st.updated;
				var upd = [ new Date(st.updated * 1000).toLocaleString() + ' (' + _('%d s ago').format(Math.max(0, age)) + ')' ];
				if (age > 3 * (st.interval || 60))
					upd.push(' ', E('strong', { 'style': 'color:' + COLOR_WARN }, _('stale')));
				rows.push(row(_('Last update'), E('td', { 'class': 'td' }, upd)));
			}
			else {
				rows.push(row(_('Last update'), E('td', { 'class': 'td' }, _('No data yet'))));
			}
		}

		return E('table', { 'class': 'table' }, rows);
	},

	renderReadings: function(data) {
		var st = data[1];
		if (!st || !st.optic)
			return E('p', {}, _('No data yet'));

		var o = st.optic, d = st.device || {};
		var rxw = isNum(st.rx_warn) ? st.rx_warn : -25;

		var readings = E('table', { 'class': 'table' }, [
			E('tr', { 'class': 'tr table-titles' }, [
				E('th', { 'class': 'th' }, _('Parameter')),
				E('th', { 'class': 'th' }, _('Value')),
				E('th', { 'class': 'th' }, _('Reference'))
			]),
			row(_('Link'), valueCell(o.link || null, o.link ? (o.link == 'ok' ? 'ok' : 'bad') : null), 'ok'),
			row(_('RX power'), valueCell(fmt(o.rx_power_dbm, 2, 'dBm'),
				level(o.rx_power_dbm, function(v) { return v > -8 || v < -28; }, function(v) { return v < rxw; })),
				_('−28 to −8 dBm (warn below %s)').format(rxw)),
			row(_('TX power'), valueCell(fmt(o.tx_power_dbm, 2, 'dBm'),
				level(o.tx_power_dbm, function(v) { return v < 0.5 || v > 5; })), _('0.5 to 5 dBm')),
			row(_('Temperature'), valueCell(fmt(o.temperature_c, 0, '°C'),
				level(o.temperature_c, function(v) { return v > 85 || v < -10; }, function(v) { return v > 70; })), _('−10 to 85 °C')),
			row(_('Voltage'), valueCell(fmt(o.voltage_mv, 0, 'mV'),
				level(o.voltage_mv, function() { return false; }, function(v) { return v < 3100 || v > 3500; })), _('3100 to 3500 mV')),
			row(_('Bias current'), valueCell(fmt(o.bias_ma, 0, 'mA'),
				level(o.bias_ma, function(v) { return v > 90; }, function(v) { return v > 70; })), _('≤ 90 mA'))
		]);

		var dash = function(v) { return (v == null || v === '') ? '—' : String(v); };
		var plain = function(label, v) {
			return E('tr', { 'class': 'tr' }, [
				E('td', { 'class': 'td', 'style': 'width:33%' }, label),
				E('td', { 'class': 'td' }, dash(v))
			]);
		};
		var module = [ o.vendor_name, o.vendor_pn ].filter(function(x) { return x; }).join(' ');

		var device = E('table', { 'class': 'table' }, [
			plain(_('Serial number'), d.sn),
			plain(_('Access mode'), d.access_mode ? String(d.access_mode).toUpperCase() : null),
			plain(_('Hardware'), d.hardware),
			plain(_('Software'), d.software),
			plain(_('Optical module'), module || null),
			plain(_('Module SN'), o.vendor_sn),
			plain(_('Date code'), o.date_code)
		]);

		return E('div', {}, [ readings, E('h4', {}, _('Device')), device ]);
	},

	renderHistory: function(data) {
		var st = data[1], h = data[2];
		var points = (h && Array.isArray(h.points)) ? h.points : [];
		var hours = uci.get('ontmon', 'main', 'history_hours') || '24';
		var children = [];

		var charts = [
			[ 1, { title: _('RX power'), unit: 'dBm', color: '#1f77b4', warn: st && isNum(st.rx_warn) ? st.rx_warn : null } ],
			[ 2, { title: _('TX power'), unit: 'dBm', color: '#2ca02c' } ],
			[ 3, { title: _('Temperature'), unit: '°C', color: '#d62728' } ]
		];

		for (var i = 0; i < charts.length; i++) {
			var svg = svgChart(points, charts[i][0], charts[i][1]);
			if (svg) {
				var div = E('div', { 'style': 'margin-bottom:1em' },
					E('div', { 'style': 'font-weight:bold' }, '%s (%s)'.format(charts[i][1].title, charts[i][1].unit)));
				div.insertAdjacentHTML('beforeend', svg);
				children.push(div);
			}
		}

		if (!children.length)
			children.push(E('p', {}, _('Not enough data yet')));

		children.push(E('p', { 'class': 'cbi-section-descr' }, [
			_('RAM history (%s h, cleared on reboot). Long-term graphs: ').format(hours),
			E('a', { 'href': L.url('admin/statistics/graphs') }, _('Statistics → Graphs'))
		]));

		return E('div', {}, children);
	},

	render: function(data) {
		var self = this;
		var statusBox = E('div', {}, this.renderStatus(data));
		var readingsBox = E('div', {}, this.renderReadings(data));
		var historyBox = E('div', {}, this.renderHistory(data));

		poll.add(function() {
			return self.load().then(function(d) {
				dom.content(statusBox, self.renderStatus(d));
				dom.content(readingsBox, self.renderReadings(d));
				dom.content(historyBox, self.renderHistory(d));
			});
		}, 10);

		return E([], [
			E('h2', {}, _('ONT Optics')),
			E('div', { 'class': 'cbi-section' }, [ E('h3', {}, _('Status')), statusBox ]),
			E('div', { 'class': 'cbi-section' }, [ E('h3', {}, _('Optical readings')), readingsBox ]),
			E('div', { 'class': 'cbi-section' }, [ E('h3', {}, _('History')), historyBox ])
		]);
	},

	handleSave: null,
	handleSaveApply: null,
	handleReset: null
});
