#!/usr/bin/env python3
"""Huawei HG8310M telnet CLI emulator for exercising the ontmon daemon.

Prints "LOGIN user=<u> ok=<bool>" and "CMD <cmd>" lines to stdout.
"""

import argparse
import asyncio
import itertools
import sys

IAC, DONT, DO, WONT, WILL, SB, SE = 255, 254, 253, 252, 251, 250, 240

OPTIC = (
    "LinkStatus  : {link}  \r\n"
    "Voltage      : 3307 (mV)\r\n"
    "Bias         : {bias} (mA)\r\n"
    "Temperature  : 62 (C)\r\n"
    "RxPower      : {rx} (dBm)\r\n"
    "TxPower      : {tx} (dBm)\r\n"
    "RfRxPower    : -- (dBm)\r\n"
    "RfOutputPower: -- (dBmV)\r\n"
    "VendorName   : HUAWEI          \r\n"
    "VendorSN     : 0000U0000000T   \r\n"
    "VendorRev    : \r\n"
    "VendorPN     : HW-BOB-0007     \r\n"
    "DateCode     : 161031\r\n"
    "\r\nsuccess!\r\nWAP>"
)

COMMANDS = {
    "display version": "hardware version          = A65.A\r\n"
    "main software version     = V3R017C10S150\r\n\r\nsuccess!\r\nWAP>",
    "display sn": "sn = 485754430000ABCD\r\n\r\nsuccess!\r\nWAP>",
    "display access mode": "access mode is gpon\r\n\r\nsuccess!\r\nWAP>",
    "display timeout": "timeout value = 5 min\r\n\r\nsuccess!\r\nWAP>",
}


def log(line):
    print(line, flush=True)


class Session:
    def __init__(self, reader, writer, args, rx_cycle):
        self.reader, self.writer, self.args, self.rx_cycle = reader, writer, args, rx_cycle
        self.pending = bytearray()
        self.state = 0  # telnet parser state for client bytes

    async def readline(self):
        """Read one line, dropping IAC sequences from the client."""
        while True:
            for sep in (b"\r", b"\n"):
                i = self.pending.find(sep)
                if i >= 0:
                    line = bytes(self.pending[:i])
                    del self.pending[: i + 1]
                    if sep == b"\r" and self.pending[:1] in (b"\n", b"\0"):
                        del self.pending[:1]
                    return line.decode(errors="replace")
            chunk = await self.reader.read(1024)
            if not chunk:
                raise ConnectionError("closed")
            for b in chunk:
                if self.state == 0:
                    if b == IAC:
                        self.state = 1
                    else:
                        self.pending.append(b)
                elif self.state == 1:
                    if b in (DO, DONT, WILL, WONT):
                        self.state = 2
                    elif b == SB:
                        self.state = 3
                    elif b == IAC:
                        self.pending.append(b)
                        self.state = 0
                    else:
                        self.state = 0
                elif self.state == 2:
                    self.state = 0
                elif self.state == 3:
                    if b == IAC:
                        self.state = 4
                elif self.state == 4:
                    self.state = 0 if b == SE else 3

    async def send(self, s):
        self.writer.write(s.encode() if isinstance(s, str) else s)
        await self.writer.drain()

    async def run(self):
        await self.send(bytes([IAC, WILL, 1, IAC, WILL, 3, IAC, DO, 24]))
        await self.send("\r\nLogin:")
        failures = 0
        while True:
            user = (await self.readline()).strip()
            if not user:
                await self.send("\r\nLogin:")
                continue
            await self.send("\r\nPassword:")
            password = await self.readline()
            ok = user == self.args.username and password == self.args.password
            log(f"LOGIN user={user} ok={ok}")
            if ok:
                await self.send("\x07\r\nPassword is default value, please modify it!\r\nWAP>")
                break
            failures += 1
            if failures >= 3:
                return
            await self.send("\r\nUsername or password invalid.\r\nLogin:")

        count = 0
        while True:
            cmd = (await self.readline()).strip()
            if not cmd:
                await self.send("\r\nWAP>")
                continue
            log(f"CMD {cmd}")
            await self.send(cmd + "\x07\r\n")
            if cmd == "quit":
                return
            if cmd == "display optic":
                count += 1
                rx = next(self.rx_cycle)
                if rx == "--":
                    out = OPTIC.format(link="nok", bias="--", rx="--", tx="--")
                else:
                    out = OPTIC.format(link="ok", bias="11", rx=rx, tx=" 2.29")
            else:
                out = COMMANDS.get(cmd, "\r\nUnknown command.\r\nWAP>")
            await self.send(out)
            if self.args.drop_after and count >= self.args.drop_after:
                log("DROP")
                return


async def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--host", default="127.0.0.1")
    p.add_argument("--port", type=int, default=2323)
    p.add_argument("--username", default="root")
    p.add_argument("--password", default="admin")
    p.add_argument("--rx", default="-21.37", help="comma list cycled per display optic; -- = link nok")
    p.add_argument("--drop-after", type=int, default=0, help="close after N 'display optic' polls (0 = never)")
    args = p.parse_args()
    rx_cycle = itertools.cycle([v.strip() for v in args.rx.split(",")])

    async def handle(reader, writer):
        try:
            await Session(reader, writer, args, rx_cycle).run()
        except (ConnectionError, asyncio.IncompleteReadError):
            pass
        finally:
            writer.close()

    server = await asyncio.start_server(handle, args.host, args.port)
    log(f"LISTEN {args.host}:{args.port}")
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    try:
        asyncio.run(main())
    except KeyboardInterrupt:
        sys.exit(0)
