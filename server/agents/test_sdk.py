"""Exercise the actual fork, including its OpenAI provider, using only a mock transport."""
import json
import unittest

import httpx

from route import plan


class AgentTests(unittest.IsolatedAsyncioTestCase):
    async def run_case(self, content, status=200):
        request = dict(url="https://provider.invalid/v1/chat/completions", key="test-only",
                       model="mock-chat", text="راجع المخزون والصلاحية",
                       tools={"stock": "المخزون", "expiry": "الصلاحية"})
        calls = []

        def respond(req):
            calls.append(json.loads(req.content))
            return httpx.Response(status, json={
                "id": "test", "model": "mock-chat", "created": 1, "object": "chat.completion",
                "choices": [{"index": 0, "finish_reason": "stop",
                             "message": {"role": "assistant", "content": content}}],
                "usage": {"prompt_tokens": 30, "completion_tokens": 10, "total_tokens": 40},
            })

        try:
            return await plan(request, transport=httpx.MockTransport(respond))
        finally:
            self.assertEqual(len(calls), 1)
            body = calls[0]
            self.assertNotIn("tools", body)
            self.assertEqual(body["max_tokens"], 64)
            messages = body["messages"]
            self.assertEqual([m["content"] for m in messages if m["role"] == "user"], [request["text"]])

    async def test_arabic_plan(self):
        self.assertEqual(await self.run_case('{"steps":["stock","expiry"]}'), ["stock", "expiry"])

    async def test_invalid_keys_and_repeated_keys(self):
        for value in ['{"steps":["stock","pay"]}', '{"steps":["stock","stock"]}', '{"steps":[]}']:
            self.assertEqual(await self.run_case(value), [])

    async def test_no_retries_or_extra_fields(self):
        for value, status in [('{"steps":["stock"],"amount":2}', 200), ('not json', 200), ('', 429)]:
            with self.assertRaises(Exception) as caught:
                await self.run_case(value, status)
            self.assertNotIsInstance(caught.exception, AssertionError)


if __name__ == "__main__":
    unittest.main()
