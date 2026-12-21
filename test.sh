#!/bin/bash
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp -d)
swiftc -module-cache-path /tmp/roam-cache Sources/{Analysis,Collectors,Storage,Ping,Session}.swift Tests/main.swift -o "$tmp/tests"
"$tmp/tests" "${1:-$tmp}"
