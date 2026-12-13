#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mkdir -p build
swiftc Names.swift tests/main.swift -o build/profile-tests
build/profile-tests
/usr/bin/python3 -B -m unittest discover -s tests
