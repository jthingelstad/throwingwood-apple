"""Choose one installed display simulator from simctl list devices available."""
import json
import re
import sys


def destination(target, devices):
    runtime, prefix = {
        "tvOS": ("tvOS", "Apple TV 4K"),
        "visionOS": ("(?:xrOS|visionOS)", "Apple Vision Pro"),
    }[target]
    options = []
    for key, group in devices.items():
        version = re.search(rf"\.{runtime}-(\d+(?:-\d+)*)$", key)
        if not version:
            continue
        for device in group:
            name = device["name"]
            if not name.startswith(prefix) or not device.get("isAvailable", True):
                continue
            options.append((tuple(map(int, version[1].split("-"))), "1080p" not in name,
                            name, device["udid"]))
    if not options:
        raise ValueError(f"No available {prefix} simulator for {target}")
    return max(options)[-1]


if __name__ == "__main__":
    print(destination(sys.argv[1], json.load(sys.stdin)["devices"]))
