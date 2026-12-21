"""Choose one installed simulator from simctl list devices available, on the newest runtime.

    xcrun simctl list devices available --json | python3 scripts/smoke_device.py <target>

Targets: iOS (iPhone 17), iPadOS (iPad Pro 13-inch (M5)), tvOS, visionOS. Every script
that boots a simulator picks it here, by UDID, so it can shut down exactly what it used.
"""
import json
import re
import sys

# target: (runtime pattern, device name, whether the name is a prefix)
DEVICES = {
    "iOS": ("iOS", "iPhone 17", False),
    "iPadOS": ("iOS", "iPad Pro 13-inch (M5)", False),
    "tvOS": ("tvOS", "Apple TV 4K", True),
    "visionOS": ("(?:xrOS|visionOS)", "Apple Vision Pro", True),
}


def destination(target, devices):
    runtime, wanted, prefix = DEVICES[target]
    options = []
    for key, group in devices.items():
        version = re.search(rf"\.{runtime}-(\d+(?:-\d+)*)$", key)
        if not version:
            continue
        for device in group:
            name = device["name"]
            matches = name.startswith(wanted) if prefix else name == wanted
            if not matches or not device.get("isAvailable", True):
                continue
            options.append((tuple(map(int, version[1].split("-"))), "1080p" not in name,
                            name, device["udid"]))
    if not options:
        raise ValueError(f"No available {wanted} simulator for {target}")
    return max(options)[-1]


if __name__ == "__main__":
    print(destination(sys.argv[1], json.load(sys.stdin)["devices"]))
