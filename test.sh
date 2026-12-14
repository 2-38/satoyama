#!/bin/bash
set -eu
mkdir -p .build
xcrun swiftc -O Sources/{StudyCheck,Math,Traits,Council,Conversation,Walkway,Stroll,Kin,Generations,Relief,Policy,Drinking,Streets,World,Geography,Environment,Community,Divergence,Ecology,Sparrow,Archive,MovieTimeline}.swift Tests/*.swift -o .build/test
.build/test "$@"
