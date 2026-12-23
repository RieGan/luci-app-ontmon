'use strict';
'require view';
'require form';

return view.extend({
	render: function() {
		var m, s, o;

		m = new form.Map('ontmon', _('ONT Optical Monitor'),
			_('Connection and alert settings. The ONT CLI closes idle sessions after 5 minutes, so the poll interval is limited to 240 s.'));

		s = m.section(form.NamedSection, 'main', 'ontmon');
		s.addremove = false;

		o = s.option(form.Flag, 'enabled', _('Enabled'));
		o.default = '1';
		o.rmempty = false;

		o = s.option(form.Value, 'host', _('ONT address'));
		o.datatype = 'host';
		o.default = '192.168.100.1';
		o.placeholder = '192.168.100.1';
		o.rmempty = false;

		o = s.option(form.Value, 'port', _('Telnet port'));
		o.datatype = 'port';
		o.default = '23';
		o.placeholder = '23';

		o = s.option(form.Value, 'username', _('Username'));
		o.default = 'root';
		o.placeholder = 'root';
		o.rmempty = false;

		o = s.option(form.Value, 'password', _('Password'));
		o.password = true;
		o.default = 'admin';

		o = s.option(form.Value, 'interval', _('Poll interval'), _('Seconds between readings (10–240).'));
		o.datatype = 'range(10,240)';
		o.default = '60';
		o.placeholder = '60';

		o = s.option(form.Value, 'rx_warn', _('RX power warning threshold'),
			_('A syslog warning is logged when RX power drops below this value (dBm).'));
		o.datatype = 'range(-40,0)';
		o.default = '-25';
		o.placeholder = '-25';

		o = s.option(form.Value, 'history_hours', _('RAM history'), _('Hours of readings kept for the overview charts (1–72).'));
		o.datatype = 'range(1,72)';
		o.default = '24';
		o.placeholder = '24';

		return m.render();
	}
});
