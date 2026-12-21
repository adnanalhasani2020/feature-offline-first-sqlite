import importlib.util
import json
import os
from pathlib import Path
from unittest import TestCase, mock

spec = importlib.util.spec_from_file_location('provider', Path(__file__).resolve().parents[1] / 'matjari_router' / 'provider.py')
provider = importlib.util.module_from_spec(spec)
spec.loader.exec_module(provider)


class ProviderTests(TestCase):
    def setUp(self):
        provider._USAGE.clear()
        env = mock.patch.dict(os.environ, {
            'MATJARI_ROUTER_DB': 'test', 'MATJARI_ROUTER_USERS': '3, 5',
            'MATJARI_ROUTER_MODEL': 'mock', 'MATJARI_ROUTER_KEY': 'fake-key',
            'MATJARI_ROUTER_URL': 'https://provider.invalid/v1/chat/completions',
        }, clear=True)
        env.start()
        self.addCleanup(env.stop)
        patch = mock.patch.object(provider.http.client, 'HTTPSConnection')
        self.client = patch.start()
        self.addCleanup(patch.stop)
        self.response = self.client.return_value.getresponse.return_value
        self.response.status = 200

    def answer(self, value):
        self.response.read.return_value = json.dumps({'choices': [{'message': {'content': value}}]}).encode()
        return provider.suggest('كم ربحت؟', 'test', 3)

    def test_no_implicit_access(self):
        for args in [('x', 'test', 4), ('x', 'other', 3), ('', 'test', 3), ('a'*501, 'test', 3)]:
            self.assertIsNone(provider.suggest(*args))
        with mock.patch.dict(os.environ, {'MATJARI_ROUTER_URL': 'http://provider.invalid/path'}):
            self.assertIsNone(self.answer('stock'))
        del os.environ['MATJARI_ROUTER_KEY']
        self.assertIsNone(self.answer('stock'))
        self.client.assert_not_called()

    def test_only_offer_keys(self):
        self.assertEqual(self.answer('profitSummary'), 'profitSummary')
        payload = json.loads(self.client.return_value.request.call_args.kwargs['body'])
        self.assertEqual(len(payload['messages']), 2)
        self.assertEqual(payload['messages'][1], {'role': 'user', 'content': 'كم ربحت؟'})
        for answer in ['https://example.org', 'submitRemoteOrder', {'action':'pay'}, 'stock and more']:
            self.assertIsNone(self.answer(answer))

    def test_multi_step_suggestions_are_all_or_nothing(self):
        self.assertEqual(self.answer('dailyBrief, stock,expiry'), 'dailyBrief,stock,expiry')
        for answer in ['stock,stock', 'stock,delete', 'stock,', 'shopping,credit,orders,stock,expiry']:
            self.assertIsNone(self.answer(answer))

    def test_bound_cost_and_no_retry(self):
        self.response.status = 429
        for _ in range(6):
            self.assertIsNone(self.answer('stock'))
        self.assertEqual(self.client.call_count, 5)

    def test_transport_failure(self):
        self.client.return_value.getresponse.side_effect = TimeoutError()
        self.assertIsNone(self.answer('stock'))
        self.client.return_value.close.assert_called_once()

    @mock.patch.dict(os.environ, {'MATJARI_ROUTER_AGENT_PYTHON': '/opt/agent/bin/python'})
    @mock.patch.object(provider.subprocess, 'run')
    def test_isolation_and_output_checks(self, run):
        run.return_value.returncode = 0
        run.return_value.stdout = b'["stock","expiry"]'
        self.assertEqual(self.answer('stock'), 'stock,expiry')
        args, kwargs = run.call_args
        self.assertNotIn('fake-key', repr(args))
        self.assertNotIn('MATJARI_ROUTER_DB', kwargs['env'])
        data = json.loads(kwargs['input'])
        self.assertEqual(set(data), {'model', 'key', 'url', 'tools', 'text'})
        self.assertEqual(data['text'], 'كم ربحت؟')
        for value in [b'["pay"]', b'["stock","stock"]', b'{}', b'["stock",{}]']:
            run.return_value.stdout = value
            self.assertIsNone(self.answer('stock'))
        self.client.assert_not_called()

    @mock.patch.dict(os.environ, {'MATJARI_ROUTER_AGENT_PYTHON': '/opt/agent/bin/python'})
    @mock.patch.object(provider.subprocess, 'run')
    def test_failed_agent_never_replays_direct_request(self, run):
        run.side_effect = provider.subprocess.TimeoutExpired('python', 18)
        self.assertIsNone(self.answer('stock'))
        run.assert_called_once()
        self.client.assert_not_called()
