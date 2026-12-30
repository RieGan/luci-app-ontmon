// Unit tests for the pure ucode modules. Run from the repo root:
//   ucode -L "$PWD/luci-app-ontmon/root/usr/share/ucode" tests/run.uc

'use strict';

import { readfile } from 'fs';
import * as telnet from 'ontmon.telnet';
import * as parse from 'ontmon.parse';
import * as alarm from 'ontmon.alarm';
import * as history from 'ontmon.history';

let failures = 0, count = 0;

function eq(a, b, what) {
	if (a !== b)
		die(sprintf('%sexpected %J, got %J', what ? what + ': ' : '', b, a));
}

function test(name, fn) {
	count++;
	try {
		fn();
		print('ok   ', name, '\n');
	}
	catch (e) {
		failures++;
		print('FAIL ', name, '\n     ', e.message, '\n', e.stacktrace[0]?.context ?? '', '\n');
	}
}

function fixture(name) {
	return readfile('tests/fixtures/' + name) ?? die('missing fixture ' + name);
}

// telnet ------------------------------------------------------------------

test('telnet: WILL ECHO/SGA accepted, other WILL refused, DO refused', () => {
	let r = telnet.new_filter().feed(chr(255, 251, 1, 255, 251, 3, 255, 251, 5, 255, 253, 24) + 'Login:');
	eq(r.text, 'Login:');
	eq(r.reply, chr(255, 253, 1, 255, 253, 3, 255, 254, 5, 255, 252, 24));
});

test('telnet: DONT/WONT produce no reply', () => {
	let r = telnet.new_filter().feed(chr(255, 254, 1, 255, 252, 3) + 'x');
	eq(r.text, 'x');
	eq(r.reply, '');
});

test('telnet: IAC sequence split across feeds', () => {
	let f = telnet.new_filter();
	let a = f.feed('ab' + chr(255)), b = f.feed(chr(253)), c = f.feed(chr(31) + 'cd');
	eq(a.text + b.text + c.text, 'abcd');
	eq(a.reply + b.reply, '');
	eq(c.reply, chr(255, 252, 31));
});

test('telnet: SB...SE removed, also when split', () => {
	let f = telnet.new_filter();
	let a = f.feed('a' + chr(255, 250, 24, 1, 2)), b = f.feed(chr(255)), c = f.feed(chr(240) + 'b');
	eq(a.text + b.text + c.text, 'ab');
	eq(c.reply, '');
});

test('telnet: IAC IAC is a literal 255', () => {
	eq(telnet.new_filter().feed('a' + chr(255, 255) + 'b').text, 'a' + chr(255) + 'b');
});

test('telnet: NUL, CR and BEL stripped', () => {
	eq(telnet.new_filter().feed('display optic' + chr(7) + '\r' + chr(0) + '\r\nWAP>').text, 'display optic\nWAP>');
});

// parse -------------------------------------------------------------------

test('parse.optic: ok fixture', () => {
	let o = parse.optic(fixture('optic_ok.txt'));
	eq(o.link, 'ok');
	eq(o.rx_power_dbm, -21.37);
	eq(o.tx_power_dbm, 2.29);
	eq(o.voltage_mv, 3307);
	eq(o.bias_ma, 11);
	eq(o.temperature_c, 62);
	eq(o.vendor_name, 'HUAWEI');
	eq(o.vendor_pn, 'HW-BOB-0007');
	eq(o.vendor_sn, '0000U0000000T');
	eq(o.date_code, '161031');
});

test('parse.optic: filtered telnet text (no CR) parses the same', () => {
	let raw = fixture('optic_ok.txt');
	eq(sprintf('%J', parse.optic(telnet.new_filter().feed(raw).text)), sprintf('%J', parse.optic(raw)));
});

test('parse.optic: nok fixture has explicit nulls', () => {
	eq(sprintf('%J', parse.optic(fixture('optic_nok.txt'))),
		'{ "link": "nok", "voltage_mv": 3307, "bias_ma": null, "temperature_c": 61, ' +
		'"rx_power_dbm": null, "tx_power_dbm": null, "vendor_name": "HUAWEI", ' +
		'"vendor_sn": "0000U0000000T", "vendor_pn": "HW-BOB-0007", "date_code": "161031" }');
});

test('parse.optic: garbage', () => {
	eq(parse.optic('Unknown command.\r\nWAP>'), null);
	eq(parse.optic(''), null);
	eq(parse.optic(null), null);
});

test('parse.version/sn/access_mode', () => {
	let v = parse.version(fixture('version.txt'));
	eq(v.hardware, 'A65.A');
	eq(v.software, 'V3R017C10S150');
	eq(parse.sn(fixture('sn.txt')), '485754430000ABCD');
	eq(parse.access_mode(fixture('access_mode.txt')), 'gpon');
	eq(parse.sn('Unknown command.'), null);
});

test('parse.conf: defaults', () => {
	let c = parse.conf('');
	eq(c.host, '192.168.100.1');
	eq(c.port, 23);
	eq(c.username, 'root');
	eq(c.password, 'admin');
	eq(c.interval, 60);
	eq(c.rx_warn, -25);
	eq(c.history_hours, 24);
});

test('parse.conf: values, clamps and invalid fallbacks', () => {
	let c = parse.conf('host=10.0.0.1\nport=2323\nusername=admin\npassword=p=w d\ninterval=90\nrx_warn=-27.5\nhistory_hours=48\n');
	eq(c.host, '10.0.0.1');
	eq(c.port, 2323);
	eq(c.username, 'admin');
	eq(c.password, 'p=w d');
	eq(c.interval, 90);
	eq(c.rx_warn, -27.5);
	eq(c.history_hours, 48);
	eq(parse.conf('interval=5').interval, 10);
	eq(parse.conf('interval=999').interval, 240);
	eq(parse.conf('interval=1.5').interval, 60);
	eq(parse.conf('interval=').interval, 60);
	eq(parse.conf('port=0').port, 23);
	eq(parse.conf('port=70000').port, 23);
	eq(parse.conf('port=abc').port, 23);
	eq(parse.conf('rx_warn=abc').rx_warn, -25);
	eq(parse.conf('rx_warn=').rx_warn, -25);
	eq(parse.conf('rx_warn=-99').rx_warn, -40);
	eq(parse.conf('rx_warn=5').rx_warn, 0);
	eq(parse.conf('history_hours=100').history_hours, 72);
	eq(parse.conf('host=\nusername=').host, '192.168.100.1');
	eq(parse.conf('password=').password, '');
});

// alarm -------------------------------------------------------------------

function events(a, o) {
	return join('|', map(a.update(o), e => e.prio + ':' + e.msg));
}

test('alarm: RX low with hysteresis', () => {
	let a = alarm.create(-25);
	eq(events(a, { link: 'ok', rx_power_dbm: -21 }), '');
	eq(events(a, { link: 'ok', rx_power_dbm: -25.6 }), 'warning:RX power low: -25.60 dBm (threshold -25.00 dBm)');
	eq(a.state().rx_low, true);
	eq(events(a, { link: 'ok', rx_power_dbm: -25.6 }), '');
	eq(events(a, { link: 'ok', rx_power_dbm: -24.6 }), '');
	eq(events(a, { link: 'ok', rx_power_dbm: null }), '');
	eq(events(a, { link: 'ok', rx_power_dbm: -24.2 }), 'notice:RX power back to normal: -24.20 dBm');
	eq(a.state().rx_low, false);
});

test('alarm: link down/up', () => {
	let a = alarm.create(-25);
	eq(events(a, { link: 'nok' }), 'err:Optical link down (LinkStatus nok)');
	eq(a.state().link_down, true);
	eq(events(a, { link: 'nok' }), '');
	eq(events(a, { link: 'ok', rx_power_dbm: -21 }), 'notice:Optical link up');
	eq(a.state().link_down, false);
});

// history -----------------------------------------------------------------

test('history: max_points drops oldest', () => {
	let h = history.create(3, 3600);
	for (let i = 1; i <= 5; i++)
		h.push([ 1000 + i, -21 ]);
	let p = h.points();
	eq(length(p), 3);
	eq(p[0][0], 1003);
	eq(sprintf('%J', p[2]), '[ 1005, -21, null, null, null, null ]');
});

test('history: trim by age', () => {
	let h = history.create(10, 100);
	h.push([ 800 ]);
	h.push([ 950 ]);
	h.push([ 1000 ]);
	h.trim(1000);
	eq(length(h.points()), 2);
	eq(h.points()[0][0], 950);
});

test('history: load filters malformed entries', () => {
	let now = time();
	let h = history.create(10, 3600);
	h.load([
		[ now - 10, -21, 2.3, 62, 11, 3307 ],
		[ now - 5, null, null, 61, null, 3300 ],
		'junk',
		[ 'ts', 1, 2, 3, 4, 5 ],
		[ now, 1, 2, 3, 4, 5, 6 ],
		[ now - 7200, 1, 2, 3, 4, 5 ]
	]);
	let p = h.points();
	eq(length(p), 2);
	eq(sprintf('%J', p[1]), `[ ${now - 5}, null, null, 61, null, 3300 ]`);
	h.load(null);
	eq(length(h.points()), 0);
});

print(`\n${count} tests, ${failures} failed\n`);
exit(failures ? 1 : 0);
