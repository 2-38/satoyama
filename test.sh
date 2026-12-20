#!/bin/bash
set -eu
mkdir -p .build
xcrun swiftc -O Sources/{Paving,Footpaths,StudyCheck,Math,Seasons,Housing,WaterLedger,Waterworks,Traits,Council,Conversation,Walkway,Stroll,Kin,ResidentLife,LifeDecisions,LifeContinuity,DailyRhythm,StreetPass,Encounters,Generations,Relief,Policy,Drinking,Streets,World,Geography,Environment,Community,Divergence,Ecology,Sparrow,SparrowNest,Archive,MovieTimeline,ViewpointTour,Viewpoints,ViewpointEdits,Journal,LineageReplay}.swift Tests/*.swift -o .build/test
.build/test "$@"
