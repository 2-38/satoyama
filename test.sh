#!/bin/bash
set -eu
mkdir -p .build
xcrun swiftc -O Sources/{Math,Traits,Council,Stroll,Kin,Generations,Relief,Policy,World,Geography,Environment,Community,Divergence,Ecology,Archive}.swift Tests/*.swift -o .build/test
.build/test "$@"
