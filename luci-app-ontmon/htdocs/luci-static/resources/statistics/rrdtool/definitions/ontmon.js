'use strict';
'require baseclass';

return baseclass.extend({
	title: _('ONT Optics'),

	rrdargs: function(graph, host, plugin, plugin_instance, dtype) {
		return [{
			title: '%H: ONT RX optical power',
			vlabel: 'dBm',
			number_format: '%5.2lf dBm',
			alt_autoscale: true,
			data: {
				instances: { gauge: [ 'rx_power' ] },
				options: {
					gauge_rx_power: { title: 'RX power', color: '1f77b4', noarea: true }
				}
			}
		}, {
			title: '%H: ONT TX optical power',
			vlabel: 'dBm',
			number_format: '%5.2lf dBm',
			alt_autoscale: true,
			data: {
				instances: { gauge: [ 'tx_power' ] },
				options: {
					gauge_tx_power: { title: 'TX power', color: '2ca02c', noarea: true }
				}
			}
		}, {
			title: '%H: ONT temperature',
			vlabel: '°C',
			number_format: '%3.0lf',
			alt_autoscale: true,
			data: {
				instances: { temperature: [ 'ont' ] },
				options: {
					temperature_ont: { title: 'Temperature', color: 'd62728', noarea: true }
				}
			}
		}, {
			title: '%H: ONT laser bias current',
			vlabel: 'mA',
			number_format: '%3.0lf',
			alt_autoscale: true,
			data: {
				instances: { current: [ 'bias' ] },
				options: {
					current_bias: { title: 'Bias current', noarea: true }
				}
			}
		}, {
			title: '%H: ONT supply voltage',
			vlabel: 'mV',
			number_format: '%4.0lf',
			alt_autoscale: true,
			data: {
				instances: { voltage: [ 'supply' ] },
				options: {
					voltage_supply: { title: 'Supply voltage', noarea: true }
				}
			}
		}];
	}
});
