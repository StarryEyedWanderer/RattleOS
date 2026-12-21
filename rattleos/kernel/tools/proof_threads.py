#!/usr/bin/env python3
"""Host-only proof-worker setting shared by candidate builds and migration."""
import os
import re
import sys


def proof_threads():
    setting = os.environ.get("RATTLE_THREADS", "auto")
    if setting == "auto":
        try:
            # Respect taskset/cpuset restrictions on the host build.
            return max(1, len(os.sched_getaffinity(0)))
        except (AttributeError, OSError):
            return os.cpu_count() or 1
    if not re.fullmatch(r"[1-9][0-9]*", setting):
        raise ValueError("RATTLE_THREADS must be auto or a positive integer")
    try:
        count = int(setting)
    except ValueError:
        raise ValueError("RATTLE_THREADS is not a representable worker count") from None
    if count > sys.maxsize:
        raise ValueError("RATTLE_THREADS is not a representable worker count")
    return count


if __name__ == "__main__":
    try:
        print(proof_threads())
    except ValueError as exc:
        sys.exit(str(exc))
