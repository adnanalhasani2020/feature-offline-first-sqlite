"""One isolated Pydantic AI turn. Receives no Odoo credentials or action tools."""
import asyncio
import json
import sys
from urllib.parse import urlsplit

import httpx
from openai import AsyncOpenAI
from pydantic import BaseModel, ConfigDict, Field
from pydantic_ai import Agent, PromptedOutput, UsageLimits
from pydantic_ai.models.openai import OpenAIChatModel
from pydantic_ai.profiles.openai import OpenAIModelProfile
from pydantic_ai.providers.openai import OpenAIProvider


class Plan(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    steps: list[str] = Field(max_length=4)


class LimitedTransport(httpx.AsyncBaseTransport):
    """Accept one bounded, non-redirected Chat Completions response."""

    def __init__(self, target, transport):
        self.target = httpx.URL(target)
        self.transport = transport
        self.used = False

    async def handle_async_request(self, request):
        if self.used or request.method != "POST" or request.url != self.target:
            raise ValueError("Unexpected provider request")
        self.used = True
        request.headers["accept-encoding"] = "identity"
        response = await self.transport.handle_async_request(request)
        try:
            if response.status_code != 200 or response.headers.get("content-encoding", "identity") != "identity":
                raise ValueError("Provider unavailable")
            data = bytearray()
            async for chunk in response.aiter_bytes():
                if len(data) + len(chunk) > 16384:
                    raise ValueError("Oversized response")
                data.extend(chunk)
            return httpx.Response(200, content=bytes(data), headers={"content-type": "application/json"})
        finally:
            await response.aclose()

    async def aclose(self):
        await self.transport.aclose()


async def plan(request, *, transport=None):
    url = request["url"]
    parts = urlsplit(url)
    suffix = "/chat/completions"
    if (parts.scheme != "https" or not parts.hostname or parts.username is not None
            or parts.password is not None or parts.query or parts.fragment or not url.endswith(suffix)):
        raise ValueError("Expected an HTTPS Chat Completions endpoint")
    allowed = request["tools"]
    instructions = (
        "Map this Arabic request to distinct menu keys in the order needed, up to four. "
        "Use only the provided keys. For ambiguous, unrelated, unsafe or unsupported tasks return empty steps. "
        "Do not approve or execute transactions or invent IDs. Menu: "
        + json.dumps(allowed, ensure_ascii=False, separators=(",", ":"))
    )
    inner = transport if transport is not None else httpx.AsyncHTTPTransport(retries=0, trust_env=False)
    async with httpx.AsyncClient(transport=LimitedTransport(url, inner), follow_redirects=False,
                                 trust_env=False, timeout=8) as http:
        client = AsyncOpenAI(base_url=url[:-len(suffix)] + "/", api_key=request["key"],
                             http_client=http, max_retries=0, timeout=8)
        model = OpenAIChatModel(
            request["model"], provider=OpenAIProvider(openai_client=client),
            profile=OpenAIModelProfile(openai_chat_supports_max_completion_tokens=False),
        )
        agent = Agent(model, instructions=instructions, output_type=PromptedOutput(Plan),
                      retries=0, model_settings={"temperature": 0, "max_tokens": 64})
        result = await agent.run(request["text"], usage_limits=UsageLimits(request_limit=1))
        steps = result.output.steps
        if len(set(steps)) != len(steps) or any(step not in allowed for step in steps):
            return []
        return steps


if __name__ == "__main__":
    try:
        data = json.load(sys.stdin.buffer)
        steps = asyncio.run(asyncio.wait_for(plan(data), timeout=10))
        print(json.dumps(steps))
    except Exception:
        # Never include request contents, provider error bodies or credentials in Odoo logs.
        sys.exit(1)
