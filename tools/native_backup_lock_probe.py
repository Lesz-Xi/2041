#!/usr/bin/env python3
"""Read-only, joined fixture actor: check two existing bundle writer-lock files from another process."""
import fcntl
import os
import signal
import stat
import sys


def main() -> int:
    if len(sys.argv) != 3:
        return 2
    signal.alarm(2)
    opened = []
    try:
        for path in sys.argv[1:]:
            fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
            opened.append(fd)
            identity = os.fstat(fd)
            if not stat.S_ISREG(identity.st_mode) or identity.st_uid != os.geteuid():
                return 2
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                print('BUNDLE_SOURCE_RESERVATION_HELD', flush=True)
                return 1
        print('BOTH_BUNDLE_RESERVATIONS_RELEASED', flush=True)
        return 0
    finally:
        for fd in opened:
            os.close(fd)


if __name__ == '__main__':
    sys.exit(main())
