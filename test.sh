#!/bin/bash
set -eu
mkdir -p .build
xcrun swiftc -O Sources/{Math,Policy,World,Archive}.swift Tests/Test.swift -o .build/test
.build/test
