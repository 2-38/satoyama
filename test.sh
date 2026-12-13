#!/bin/bash
set -eu
mkdir -p .build
xcrun swiftc -O Sources/{Math,Traits,Kin,Generations,Relief,Policy,World,Geography,Environment,Community,Ecology,Archive}.swift Tests/*.swift -o .build/test
.build/test
