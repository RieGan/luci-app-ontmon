// Minimal telnet option negotiation filter (RFC 854/855).
// Refuses every option we are asked to enable; accepts the server's
// ECHO and SUPPRESS-GO-AHEAD; strips sub-negotiation, NUL, CR and BEL.

'use strict';

const IAC = 255, DONT = 254, DO = 253, WONT = 252, WILL = 251, SB = 250, SE = 240;

// States: "data", "iac", "opt" (expecting option byte after DO/DONT/WILL/WONT),
// "sb" (inside sub-negotiation), "sb_iac" (IAC seen inside sub-negotiation)
const Filter = {
	feed: function(chunk) {
		let text = [], reply = [];

		for (let i = 0; i < length(chunk); i++) {
			let b = ord(chunk, i);

			switch (this.st) {
			case 'data':
				if (b == IAC)
					this.st = 'iac';
				// NUL would end the subject string of ucode's regex functions
				else if (b != 0 && b != 7 && b != 13)
					push(text, chr(b));
				break;

			case 'iac':
				if (b == IAC) {
					push(text, chr(IAC));
					this.st = 'data';
				}
				else if (b == DO || b == DONT || b == WILL || b == WONT) {
					this.verb = b;
					this.st = 'opt';
				}
				else {
					this.st = (b == SB) ? 'sb' : 'data'; // else NOP, GA, etc.
				}
				break;

			case 'opt':
				if (this.verb == DO)
					push(reply, chr(IAC, WONT, b));
				else if (this.verb == WILL)
					push(reply, chr(IAC, (b == 1 || b == 3) ? DO : DONT, b));
				this.st = 'data';
				break;

			case 'sb':
				if (b == IAC)
					this.st = 'sb_iac';
				break;

			case 'sb_iac':
				this.st = (b == SE) ? 'data' : 'sb';
				break;
			}
		}

		return { text: join('', text), reply: join('', reply) };
	}
};

export function new_filter() {
	return proto({ st: 'data', verb: null }, Filter);
};
