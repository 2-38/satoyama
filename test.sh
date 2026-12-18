#!/bin/bash
set -eu
mkdir -p .build
xcrun swiftc -O Sources/{Paving,Footpaths,StudyCheck,Math,Seasons,Traits,Council,Conversation,Walkway,Stroll,Kin,Generations,Relief,Policy,Drinking,Streets,World,Geography,Environment,Community,Divergence,Ecology,Sparrow,SparrowNest,Archive,MovieTimeline,Viewpoints}.swift Tests/*.swift -o .build/test
.build/test "$@"
