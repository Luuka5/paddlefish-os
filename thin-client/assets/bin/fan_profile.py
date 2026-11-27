#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Kostiantyn Andriiuk <konstantin@andriyuk.com>
"""Set the CPU fan trips to 50 C; let the kernel control PWM and thermal protection."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import platform
import stat
import struct
import sys
import time

DT = Path('/sys/firmware/devicetree/base')
THERMAL = Path('/sys/class/thermal')
KERNEL = '6.6.98-vendor-sun60iw2'
NAMES = ('cpub_thermal_zone', 'cpul_thermal_zone')


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def cells(path):
    data = path.read_bytes()
    require(0 < len(data) <= 128 and len(data) % 4 == 0, 'Invalid device-tree cells: '+str(path))
    return list(struct.unpack('>'+'I'*(len(data)//4), data))


def inspect():
    require(platform.system() == 'Linux' and platform.machine() in ('aarch64', 'arm64') and
            platform.release() == KERNEL, 'Requires Orange Pi Zero 3W kernel '+KERNEL)
    require((DT/'model').read_bytes().rstrip(b'\0\n') == b'Orange Pi Zero 3W', 'Unexpected board model')
    fan = DT/'soc@3000000/pwm-fan'
    require((fan/'compatible').read_bytes().rstrip(b'\0') == b'pwm-fan', 'Unexpected fan driver')
    require(cells(fan/'cooling-levels') == [0, 50, 102, 170, 255], 'Fan PWM levels differ')
    fan_handle = cells(fan/'phandle')
    require(len(fan_handle) == 1, 'Invalid fan phandle')
    zones = {}
    for path in THERMAL.glob('thermal_zone*'):
        name = (path/'type').read_text().strip()
        if name in NAMES:
            require(name not in zones, 'Duplicate CPU thermal zone')
            zones[name] = path
    require(set(zones) == set(NAMES), 'CPU thermal zones are not ready')
    before = {}
    for name, zone in zones.items():
        node = DT/'thermal-zones'/name
        trip = node/'trips/trip-point@0'
        require(cells(trip/'temperature') == [55000] and cells(trip/'hysteresis') == [2000],
                'Device-tree fan trip changed')
        trip_handle = cells(trip/'phandle')
        require(len(trip_handle) == 1, 'Invalid trip phandle')
        maps = [m for m in (node/'cooling-maps').iterdir() if m.is_dir() and
                cells(m/'trip') == trip_handle]
        require(bool(maps) and all(cells(m/'cooling-device') ==
                [fan_handle[0], 0xffffffff, 0xffffffff] for m in maps),
                'First CPU trip must control only the expected PWM fan')
        require((zone/'policy').read_text().strip() == 'step_wise', 'Unexpected thermal governor')
        for index, kind in ((0, 'passive'), (1, 'passive'), (2, 'critical')):
            require((zone/f'trip_point_{index}_type').read_text().strip() == kind, 'Trip type changed')
        for file, value in (('trip_point_0_hyst', 2000), ('trip_point_1_temp', 90000),
                            ('trip_point_2_temp', 110000)):
            require(int((zone/file).read_text()) == value, 'Thermal protection changed: '+file)
        old = int((zone/'trip_point_0_temp').read_text())
        require(old in (45000, 50000, 55000), 'Unexpected existing fan threshold')
        before[name] = old
    return zones, before


def apply(zones, before, target):
    require(target in (50000, 55000), 'Unsupported threshold')
    changed = []
    try:
        for name in NAMES:
            path = zones[name]/'trip_point_0_temp'
            require(int(path.read_text()) == before[name], 'Fan policy changed during apply')
            if before[name] != target:
                changed.append(name)
                path.write_text(str(target)+'\n')
            require(int(path.read_text()) == target, 'Fan trip readback differs')
    except BaseException:
        errors = []
        for name in reversed(changed):
            try:
                path = zones[name]/'trip_point_0_temp'
                require(int(path.read_text()) in (before[name], target), 'Concurrent threshold change')
                path.write_text(str(before[name])+'\n')
                require(int(path.read_text()) == before[name], 'Restore readback differs')
            except (OSError, ValueError, RuntimeError) as exc:
                errors.append(str(exc))
        if errors:
            raise RuntimeError('Fan restore needs attention: '+'; '.join(errors))
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply', action='store_true', help='Write the fan trips')
    parser.add_argument('--restore-default', action='store_true', help='Use the original 55 C trip')
    parser.add_argument('--wait', type=int, default=0, choices=range(26), metavar='0..25')
    args = parser.parse_args()
    target = 55000 if args.restore_default else 50000
    deadline = time.monotonic()+args.wait
    while True:
        try:
            zones, before = inspect()
            break
        except (OSError, ValueError, RuntimeError):
            if time.monotonic() >= deadline:
                raise
            time.sleep(.5)
    if args.apply:
        require(os.geteuid() == 0, '--apply requires sudo')
        lock = Path('/run/perideck-fan-profile.lock')
        fd = os.open(lock, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
        try:
            info = os.fstat(fd)
            require(stat.S_ISREG(info.st_mode) and info.st_uid == 0 and not info.st_mode & 0o022,
                    'Unsafe fan lock')
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            zones, before = inspect()
            apply(zones, before, target)
        finally:
            os.close(fd)
    print(json.dumps({'applied':args.apply, 'target_c':target/1000,
                      'before_mC':before, 'hysteresis_c':2}))


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, RuntimeError) as exc:
        sys.exit(str(exc))
