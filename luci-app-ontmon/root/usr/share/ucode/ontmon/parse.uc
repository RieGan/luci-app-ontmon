// Parsers for Huawei ONT (WAP> CLI) output and the daemon config file.

'use strict';

function num(s) {
	let m = match(s ?? '', /[-+]?[0-9]+\.?[0-9]*/);
	return m ? +m[0] : null;
}

function str(s) {
	s = trim(s ?? '');
	return length(s) ? s : null;
}

// Every reading is always present; unavailable ones ("--") are null.
export function optic(text) {
	let kv = {};

	for (let line in split(text ?? '', '\n')) {
		let m = match(line, /^\s*([A-Za-z0-9]+)\s*:(.*)$/);
		if (m)
			kv[m[1]] = trim(m[2]);
	}

	if (kv.LinkStatus == null)
		return null;

	return {
		link: lc(kv.LinkStatus),
		voltage_mv: num(kv.Voltage),
		bias_ma: num(kv.Bias),
		temperature_c: num(kv.Temperature),
		rx_power_dbm: num(kv.RxPower),
		tx_power_dbm: num(kv.TxPower),
		vendor_name: str(kv.VendorName),
		vendor_sn: str(kv.VendorSN),
		vendor_pn: str(kv.VendorPN),
		date_code: str(kv.DateCode)
	};
};

export function version(text) {
	return {
		hardware: match(text, /hardware version\s*=\s*(\S+)/)?.[1],
		software: match(text, /main software version\s*=\s*(\S+)/)?.[1]
	};
};

export function sn(text) {
	return match(text, /sn\s*=\s*([0-9A-Fa-f]+)/)?.[1];
};

export function access_mode(text) {
	return match(text, /access mode is\s+([A-Za-z0-9]+)/)?.[1];
};

function to_int(v) {
	return match(v ?? '', /^\s*[-+]?[0-9]+\s*$/) ? +v : null;
}

function to_num(v) {
	return match(v ?? '', /^\s*[-+]?([0-9]+\.?[0-9]*|\.[0-9]+)\s*$/) ? +v : null;
}

function clamp(n, lo, hi) {
	return (n == null) ? null : max(lo, min(hi, n));
}

export function conf(text) {
	let raw = {};

	for (let line in split(text ?? '', '\n')) {
		let m = match(line, /^([A-Za-z0-9_]+)=(.*)$/);
		if (m)
			raw[m[1]] = m[2];
	}

	let port = to_int(raw.port);

	return {
		host: raw.host || '192.168.100.1',
		port: (port >= 1 && port <= 65535) ? port : 23,
		username: raw.username || 'root',
		password: raw.password ?? 'admin',
		interval: clamp(to_int(raw.interval), 10, 240) ?? 60,
		rx_warn: clamp(to_num(raw.rx_warn), -40, 0) ?? -25,
		history_hours: clamp(to_int(raw.history_hours), 1, 72) ?? 24
	};
};
