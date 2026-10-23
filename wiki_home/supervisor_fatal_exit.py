#!/usr/bin/python3
"""Stop Supervisor when an essential web process exits."""

import subprocess
import sys

ESSENTIAL = {"nginx", "php-fpm"}

while True:
    sys.stdout.write("READY\n")
    sys.stdout.flush()

    header = sys.stdin.readline()
    if not header:
        break
    fields = dict(item.split(":", 1) for item in header.split() if ":" in item)
    payload = sys.stdin.read(int(fields.get("len", "0")))
    payload_fields = dict(
        item.split(":", 1) for item in payload.split() if ":" in item
    )

    sys.stdout.write("RESULT 2\nOK")
    sys.stdout.flush()

    if payload_fields.get("processname") in ESSENTIAL:
        print(
            f"Essential process {payload_fields['processname']} exited; stopping container",
            file=sys.stderr,
            flush=True,
        )
        subprocess.run(
            [
                "/usr/bin/supervisorctl",
                "-c",
                "/etc/supervisor/supervisord.conf",
                "shutdown",
            ],
            check=False,
        )
        break
