"""Run with the official mcp==2.3.0 client against --benchmark --agent-test."""
import asyncio
import json
import sys
from mcp import Client, StdioServerParameters

async def check():
    transport=StdioServerParameters(command=sys.argv[1],args=["--study","mcp"])
    async with Client(transport) as client:
        tools=await client.list_tools()
        print("modern list",type(tools),flush=True)
        entries=getattr(tools,"tools",tools)
        assert "water_result" in [tool.name for tool in entries]
        if "--live" in sys.argv:
            reply=await client.call_tool("observe",{"section":"people"})
            world=json.loads(reply.content[0].text)
            print("modern observed",world["world"],world["tick"],len(world["people"]))
            assert world["ok"]
asyncio.run(check())
