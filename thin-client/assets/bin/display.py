#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0 AND MIT
# Copyright 2026 Kostiantyn Andriiuk <konstantin@andriyuk.com>
# Adapted for the Paddlefish thin client by the Paddlefish OS authors.
"""Generic USB-C DisplayPort readiness and EDID helper.

Derived from Perideck's integrations/xreal/lib/controller.py and core.py:
Type-C DP readiness, EDID validation and a single bounded detect/on reprobe.

Removed as out of scope for a Wayland/niri thin client on a generic USB-C DP
monitor: the XREAL 1S USB identity check, the 21:9/32:9/16:18 native-mode
table, xrandr mode application, the modetest DE-0 bootstrap, USB VBUS
power-reset and all Xorg/Xfce session coupling. This helper never sets modes;
niri picks the mode from the EDID. Use 'status' to inspect, 'rescan' to retry
the connector, and 'wait' at boot (paddlefish-display.service).
"""
import argparse
import json
import os
from pathlib import Path
import stat
import sys
import time

DRM = Path('/sys/class/drm')
TYPEC = Path('/sys/class/typec')
RUN = Path('/run/paddlefish-display')
REPROBE = RUN / 'edid-reprobe.json'
HEADER = bytes.fromhex('00ffffffffffff00')


def connectors():
    for path in sorted(DRM.glob('card[0-9]*-*')):
        if (path / 'status').is_file():
            yield path


def typec_partner():
    for path in sorted(TYPEC.glob('port*-partner/port*-partner.*')):
        if (path / 'active').is_file():
            return path
    return None


def transport_ready():
    """True/False when Type-C DP info exists, None when there is no partner."""
    partner = typec_partner()
    if partner is None:
        return None
    try:
        active = (partner / 'active').read_text().strip()
        hpd = (partner / 'displayport/hpd').read_text().strip()
    except OSError:
        return False
    return active == 'yes' and hpd in ('1', 'yes')


def read_edid(path):
    try:
        return (path / 'edid').read_bytes()
    except OSError:
        return b''


def valid_edid(data):
    if len(data) < 128 or len(data) > 4096 or len(data) != 128 * (1 + data[126]):
        return False
    if data[:8] != HEADER:
        return False
    return all(sum(data[i:i + 128]) % 256 == 0 for i in range(0, len(data), 128))


def preferred_mode(data):
    if not valid_edid(data) or len(data) < 72:
        return None
    descriptor = data[54:72]
    clock = int.from_bytes(descriptor[:2], 'little') * 10000
    if not clock:
        return None
    width = descriptor[2] + ((descriptor[4] >> 4) << 8)
    height = descriptor[5] + ((descriptor[7] >> 4) << 8)
    h_total = width + descriptor[3] + ((descriptor[4] & 15) << 8)
    v_total = height + descriptor[6] + ((descriptor[7] & 15) << 8)
    if not h_total or not v_total:
        return None
    return {'width': width, 'height': height,
            'refresh_hz': round(clock / h_total / v_total, 2)}


def boot_id():
    try:
        return Path('/proc/sys/kernel/random/boot_id').read_text().strip()
    except OSError:
        return 'unknown'


def drm_master_busy():
    """Refuse a detect/on reprobe while a compositor owns the DRM device."""
    try:
        card = Path('/dev/dri/card0').resolve()
    except OSError:
        return False
    for proc in Path('/proc').glob('[0-9]*'):
        try:
            for descriptor in (proc / 'fd').iterdir():
                try:
                    if descriptor.resolve() == card:
                        return True
                except (OSError, RuntimeError):
                    continue
        except OSError:
            continue
    return False


def save_json(path, value):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
    try:
        with os.fdopen(fd, 'w') as out:
            json.dump(value, out, separators=(',', ':'))
            out.flush()
            os.fsync(out.fileno())
    except BaseException:
        raise


def load_json(path, default=None):
    try:
        return json.loads(Path(path).read_text())
    except (OSError, ValueError):
        return default


def attempt_reprobe(connector):
    """One bounded detect/on cycle per boot when a connected EDID is empty."""
    if drm_master_busy():
        return 'skipped: niri or another compositor holds /dev/dri/card0'
    try:
        RUN.mkdir(mode=0o755, exist_ok=True)
        info = RUN.lstat()
        if (not stat.S_ISDIR(info.st_mode) or info.st_uid != 0
                or info.st_mode & 0o022):
            return 'skipped: unsafe runtime directory'
    except OSError as exc:
        return 'skipped: ' + str(exc)
    key = {'boot': boot_id(), 'connector': connector.name}
    record = load_json(REPROBE, {})
    if not isinstance(record, dict):
        record = {}
    if record.get('key') != key:
        try:
            save_json(REPROBE, {'key': key, 'attempted': False,
                                'first_seen': time.time()})
        except OSError as exc:
            return 'skipped: ' + str(exc)
        return 'deferred: waiting 3 s before the single EDID reprobe'
    if record.get('attempted'):
        return 'no-op: reprobe already attempted this boot'
    if time.time() - float(record.get('first_seen', 0)) < 3:
        return 'deferred: waiting 3 s before the single EDID reprobe'
    record['attempted'] = True
    try:
        save_json(REPROBE, record)
        (connector / 'status').write_text('detect\n')
        time.sleep(1)
        (connector / 'status').write_text('on\n')
    except OSError as exc:
        return 'failed: ' + str(exc)
    return 'performed one detect/on reprobe'


def status_info():
    partner = typec_partner()
    result = {
        'typec_partner': str(partner) if partner else None,
        'typec_dp_ready': transport_ready(),
        'drm_master_busy': drm_master_busy(),
        'connectors': [],
    }
    for connector in connectors():
        try:
            state = (connector / 'status').read_text().strip()
        except OSError:
            state = 'unknown'
        edid = read_edid(connector)
        result['connectors'].append({
            'name': connector.name,
            'status': state,
            'edid_bytes': len(edid),
            'edid_valid': valid_edid(edid),
            'preferred_mode': preferred_mode(edid),
        })
    return result


def emit(value):
    print(json.dumps(value, separators=(',', ':'), sort_keys=True))


def cmd_status():
    emit(status_info())
    return 0


def cmd_rescan():
    info = status_info()
    action = None
    for connector in info['connectors']:
        if connector['status'] == 'connected':
            action = attempt_reprobe(DRM / connector['name'])
            break
    emit({'action': action, **status_info()})
    return 0


def cmd_wait(timeout):
    end = time.monotonic() + timeout
    last_action = None
    while True:
        info = status_info()
        if any(c['status'] == 'connected' and c['edid_valid']
               for c in info['connectors']):
            emit({'result': 'ready', 'action': last_action, **info})
            return 0
        if (info['typec_partner'] is None
                and not any(c['status'] == 'connected'
                            for c in info['connectors'])):
            emit({'result': 'no-display', 'action': last_action, **info})
            return 0
        if info['typec_dp_ready'] is not False:
            for connector in info['connectors']:
                if connector['status'] == 'connected':
                    last_action = attempt_reprobe(DRM / connector['name'])
                    break
        if time.monotonic() >= end:
            emit({'result': 'timeout', 'action': last_action, **info})
            return 0
        time.sleep(1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', nargs='?', default='status',
                        choices=('status', 'rescan', 'wait'))
    parser.add_argument('--timeout', type=int, default=25,
                        help='seconds to wait for DP readiness (wait only)')
    args = parser.parse_args()
    if args.command == 'status':
        return cmd_status()
    if args.command == 'rescan':
        return cmd_rescan()
    return cmd_wait(max(0, min(args.timeout, 60)))


if __name__ == '__main__':
    try:
        sys.exit(main())
    except (OSError, ValueError, RuntimeError) as exc:
        print(json.dumps({'error': str(exc)}), file=sys.stderr)
        sys.exit(1)
