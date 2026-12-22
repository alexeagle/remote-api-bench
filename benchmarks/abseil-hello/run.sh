#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 ]]; then
    echo "Usage: $0 REMOTE_EXECUTOR [BAZEL_TEST_FLAGS...]" >&2
    exit 2
fi

remote_executor=$1
shift
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

bazel=${BAZEL:-bazel}
"$bazel" --nosystem_rc --nohome_rc clean
exec "$bazel" --nosystem_rc --nohome_rc test \
    --color=no --curses=no --config=remote-ubuntu-22-04 \
    --remote_executor="$remote_executor" --disk_cache= \
    "$@" @abseil-hello//:hello_test
