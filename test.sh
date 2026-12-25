#!/bin/bash
set -eu
mkdir -p .build
xcrun swiftc -O Sources/{Paving,Footpaths,StudyCheck,Math,Seasons,Horizons,Letters,Housing,WaterLedger,Waterworks,Traits,Council,Conversation,Walkway,Stroll,Kin,ResidentLife,LifeDecisions,LifeContinuity,DailyRhythm,StreetPass,Encounters,Generations,Relief,Policy,Drinking,Streets,World,Geography,Environment,Ambience,SandboxDisasters,TerrainSculpt,Community,Divergence,Ecology,Sparrow,SparrowNest,Wagtails,Archive,MovieTimeline,ViewpointTour,Viewpoints,ViewpointEdits,Journal,LineageReplay}.swift Tests/*.swift -o .build/test
.build/test "$@"
