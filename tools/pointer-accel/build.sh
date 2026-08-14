#!/usr/bin/env bash
# Build accelshim.so. Nothing here needs root.
set -euo pipefail

cd "$(dirname "$0")"

CFLAGS=(-O2 -Wall -Wextra -fPIC -shared)

# libinput's headers are in the default include path here, so --cflags is empty;
# read it into an array anyway rather than hardcoding, but do not let an empty
# result become a stray empty argv entry (ld reads that as a filename).
read -r -a LIBINPUT_CFLAGS <<<"$(pkg-config --cflags libinput)"

gcc "${CFLAGS[@]}" ${LIBINPUT_CFLAGS[@]+"${LIBINPUT_CFLAGS[@]}"} \
    -o accelshim.so accelshim.c \
    -linput -ldl

echo "built $(pwd)/accelshim.so"

# Parser test. Compiled separately (it #includes the .c) so the shipped .so
# carries none of it.
gcc -O1 -Wall -Wextra ${LIBINPUT_CFLAGS[@]+"${LIBINPUT_CFLAGS[@]}"} \
    -o selftest selftest.c -linput -ldl
./selftest

# Preflight harness. Built here, run under sudo -- see README.md. It is the only
# test that exercises the hooks against a real device, which is the thing the
# /bin/true load test cannot do.
gcc -O1 -Wall -Wextra ${LIBINPUT_CFLAGS[@]+"${LIBINPUT_CFLAGS[@]}"} \
    -o devtest devtest.c -linput
echo "built $(pwd)/devtest"

gcc -O1 -Wall -Wextra ${LIBINPUT_CFLAGS[@]+"${LIBINPUT_CFLAGS[@]}"} \
    -o measure measure.c -linput -lm
echo "built $(pwd)/measure"

# Loading the shim into a trivial process proves the .so resolves every symbol
# it needs. It cannot prove the hooks behave, but it does catch the failure mode
# that matters most -- a shim that aborts on load would take niri down with it.
if LD_PRELOAD="$(pwd)/accelshim.so" /bin/true; then
    echo "load test: ok"
else
    echo "load test: FAILED -- do not install this" >&2
    exit 1
fi
