#!/bin/bash
set -eu
mkdir -p .build
xcrun swiftc -O Sources/{Math,Policy,World,Geography,Environment,Ecology,Archive}.swift Tests/*.swift -o .build/test
.build/test
