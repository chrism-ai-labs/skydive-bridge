"""Call one registered tool over stdio, using the same path as Codex."""
import asyncio
import json
import os
from pathlib import Path
import sys

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client


async def call():
    keys = ("SKYDIVE_HOST", "SKYDIVE_ALLOW_ACTIONS", "SKYDIVE_ALLOW_COPY", "SSH_AUTH_SOCK")
    spec = StdioServerParameters(command=sys.executable,
        args=[str(Path(__file__).with_name("server.py"))],
        env={k: os.environ[k] for k in keys if k in os.environ})

    async with stdio_client(spec) as (read, write), ClientSession(read, write) as session:
        await session.initialize()
        if len(sys.argv) == 1:
            print([t.name for t in (await session.list_tools()).tools])
            return 0
        reply = await session.call_tool(sys.argv[1], json.loads(sys.argv[2]) if len(sys.argv) > 2 else {})
        print(reply.content[0].text)
        return int(reply.isError)


if __name__ == "__main__":
    sys.exit(asyncio.run(call()))
