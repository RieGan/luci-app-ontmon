# luci-app-ontmon

LuCI app for OpenWrt that monitors the optical module of a Huawei GPON ONT (RX/TX
power, temperature, supply voltage, laser bias current) through the ONT's telnet
CLI (`WAP>` prompt).

## Features

- A small ucode daemon keeps **one persistent telnet session** to the ONT and runs
  `display optic` every poll interval. No re-login per reading.
- **Status → ONT Optics → Overview**: service and connection state, live readings
  colour-coded against reference ranges, device information (serial number,
  access mode, hardware/software version, optical module), and SVG charts of RX
  power, TX power and temperature from an in-RAM history.
- **Status → ONT Optics → Settings**: ONT address, credentials, poll interval, RX
  warning threshold and history length.
- **Syslog alerts** (edge-triggered) for link loss and low RX power.
- **collectd / LuCI Statistics** integration: an exec input is registered
  automatically, and **Statistics → Graphs → ONT Optics** shows long-term RRD
  graphs of all five readings.

## Compatibility

- Tested: Huawei HG8310M, firmware V3R017C10S150, GPON.
- Other Huawei ONTs with the same `WAP>` CLI and `display optic` command should work.
- OpenWrt 24.10 (`.ipk`, opkg) and 25.12 or newer (`.apk`, apk). The package works on
  every architecture.

## Install

Download the file for your OpenWrt version from the
[releases page](https://github.com/RieGan/luci-app-ontmon/releases), copy it to
the router and install it.

OpenWrt 25.12 or newer:

```sh
scp -O luci-app-ontmon-*.apk root@192.168.1.1:/tmp/
ssh root@192.168.1.1 'apk update && apk add --allow-untrusted /tmp/luci-app-ontmon-*.apk'
```

`--allow-untrusted` is needed because the package is not signed by OpenWrt.

OpenWrt 24.10:

```sh
scp -O luci-app-ontmon_*_all.ipk root@192.168.1.1:/tmp/
ssh root@192.168.1.1 'opkg update && opkg install /tmp/luci-app-ontmon_*.ipk'
```

This also pulls in `luci-app-statistics`, `collectd` and `collectd-mod-exec`.
The router must be able to reach the ONT's management address (typically a
`modem` interface with an address in 192.168.100.0/24).

## Configuration

`/etc/config/ontmon`, section `main` (also editable in the Settings page):

| Option | Default | Description |
|---|---|---|
| `enabled` | `1` | Run the daemon |
| `host` | `192.168.100.1` | ONT address |
| `port` | `23` | Telnet port |
| `username` | `root` | ONT CLI user |
| `password` | `admin` | ONT CLI password |
| `interval` | `60` | Seconds between readings, 10–240 |
| `rx_warn` | `-25` | RX power warning threshold in dBm, -40–0 |
| `history_hours` | `24` | Hours of RAM history for the overview charts, 1–72 |

After editing the file by hand, run `reload_config` (Save & Apply in LuCI does this).

## How it works

- The ONT CLI closes idle sessions after 5 minutes, so the poll interval is
  capped at 240 s and each poll doubles as the keep-alive.
- `/etc/init.d/ontmon` (procd) renders the UCI config to
  `/var/run/ontmon/ontmon.conf` (mode 0600) and starts `/usr/sbin/ontmon` as user
  `nobody`.
- The daemon writes `/var/run/ontmon/status.json` (current state and readings)
  and `/var/run/ontmon/history.json` (RAM history, cleared on reboot).
- `/usr/libexec/ontmon/collectd-exec` is run by collectd's exec plugin and turns
  `status.json` into `PUTVAL` lines (plugin `ontmon`: `gauge-rx_power`,
  `gauge-tx_power`, `temperature-ont`, `current-bias`, `voltage-supply`).
- Connection errors are retried with a backoff of 10 s doubling to 300 s. A
  rejected login is retried only every 600 s, to avoid locking the ONT account.
- Manual telnet sessions to the ONT work while the daemon is running (verified on
  the HG8310M).

## Syslog messages

`logread -e ontmon`:

| Priority | Message |
|---|---|
| notice | `Connected to ONT <host> (SN <sn>, <mode>)` |
| warning | `Connection to ONT lost: <error>` |
| err | `Login to ONT failed; retrying in 600 s` |
| err | `Optical link down (LinkStatus <status>)` |
| notice | `Optical link up` |
| warning | `RX power low: <rx> dBm (threshold <rx_warn> dBm)` |
| notice | `RX power back to normal: <rx> dBm` (after recovering 0.5 dB above the threshold) |

## Security notes

- The ONT password is stored in plain text in `/etc/config/ontmon` (mode 0600,
  set at install) and in `/var/run/ontmon/ontmon.conf` (mode 0600, owned by
  `nobody`).
- The daemon runs unprivileged as `nobody`.
- Telnet is unencrypted; the ONT credentials are visible to anyone who can sniff
  the router–ONT link. Many ONTs ship with well-known default credentials — change
  them if your ISP allows it.

## Development

```sh
scripts/check.sh                 # unit tests, JS/ucode/Python syntax, JSON, shellcheck
scripts/build-ipk.sh             # build dist/luci-app-ontmon_<ver>_all.ipk without the SDK
scripts/deploy.sh [--reinstall] [root@192.168.1.1]   # build, copy and opkg install (24.10)
```

`check.sh` needs `node`, `python3`, `jq`, plus `ucode` and `shellcheck` (or podman;
docker also works for `ucode`).

### Fake ONT

`tests/fake_ont.py` emulates the HG8310M CLI for testing failure paths:

```sh
python3 tests/fake_ont.py --port 2323 --rx "-21,-25.6,-24.2"   # RX values cycled per poll; "--" = link down
python3 tests/fake_ont.py --drop-after 3                        # close the session after 3 polls
python3 tests/fake_ont.py --password other                      # reject the daemon's login
```

To point a router at it without opening firewall ports on the PC, use a reverse
tunnel and change the ONT address:

```sh
ssh -N -R 2323:127.0.0.1:2323 root@192.168.1.1 &
ssh root@192.168.1.1 'uci set ontmon.main.host=127.0.0.1; uci set ontmon.main.port=2323; uci commit ontmon; reload_config'
```

### Release

1. Bump `PKG_VERSION` (and reset `PKG_RELEASE`) in `luci-app-ontmon/Makefile`.
2. Commit, then tag and push: `git tag vX.Y.Z && git push origin main vX.Y.Z`.
3. CI builds the package with the OpenWrt SDK and attaches the `.ipk`
   and the `.apk` to the GitHub release.

## License

Apache-2.0, see [LICENSE](LICENSE).
