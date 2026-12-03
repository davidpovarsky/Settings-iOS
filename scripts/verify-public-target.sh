#!/bin/sh
set -eu
exec /usr/bin/python3 "${SRCROOT}/scripts/verify-public-target.py" --root "${SRCROOT}"
