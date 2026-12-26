import json
import os
import unittest
from unittest.mock import patch
import pathlib
import sys
import types

# Load just the pure Python planner without importing Odoo.
package = types.ModuleType("chat_test_package")
package.__path__ = [str(pathlib.Path(__file__).resolve().parents[1] / "server" / "matjari_router")]
sys.modules[package.__name__] = package
from chat_test_package import conversation as chat, provider


class Conversation(unittest.TestCase):
    def test_layout(self):
        view = dict(text='متابعة', fields=['expiry', 'requested'], actions=['stock'], panel='orders')
        self.assertEqual(chat.layout(view), view)
        self.assertEqual(chat.layout({'text': 'أي متجر؟'})['actions'], [])

    def test_rejects_untrusted_values(self):
        for bad in [None, {}, {'fields': ['expiry'] * 2}, {'actions': ['delete']},
                    {'panel': 'orders', 'actions': ['orders']}, {'text': 'ok', 'amount': 5},
                    {'text': 'a' * 601}, {'panel': {}}, {'fields': ['balance']},
                    {'actions': ['credit', 'family', 'orders', 'stock', 'shopping']}]:
            self.assertIsNone(chat.layout(bad))

    @patch.dict(os.environ, dict(MATJARI_CHAT_USERS='2', MATJARI_CHAT_KEY='test', MATJARI_ROUTER_DB='demo'))
    @patch.object(chat.http.client, 'HTTPConnection')
    def test_local(self, http):
        for args in [('x', [], 'demo', 3), ('x', [], 'other', 2), ('x', ['a'] * 5, 'demo', 2)]:
            self.assertIsNone(chat.compose(*args))
        http.assert_not_called()
        response = http.return_value.getresponse.return_value
        response.status = 200
        response.read.return_value = json.dumps({'choices': [{'message': {'content': '{"panel":"orders"}'}}]}).encode()
        with patch.dict(provider._USAGE, {}, clear=True):
            self.assertEqual(chat.compose('التالي', ['panel=stock'], 'demo', 2)['panel'], 'orders')
            # The local phone model is intentionally allowed 90 seconds.
            http.assert_called_once_with('127.0.0.1', 18081, timeout=90)
            self.assertIn('panel=stock', json.loads(http.return_value.request.call_args.args[2])['messages'][1]['content'])
            response.read.return_value = b'bad'
            self.assertIsNone(chat.compose('x', [], 'demo', 2))
            response.read.side_effect = TimeoutError()
            self.assertIsNone(chat.compose('x', [], 'demo', 2))

class Gemini(unittest.TestCase):
    @patch.dict(os.environ, dict(MATJARI_GEMINI_KEY='fake', MATJARI_ROUTER_DB='demo'))
    @patch.object(chat.http.client, 'HTTPSConnection')
    def test_gemini(self, http):
        self.assertIsNone(chat.gemini('x','demo',3))
        http.assert_not_called()
        response=http.return_value.getresponse.return_value
        response.status=200
        def reply(value):
            response.read.return_value=json.dumps({'candidates':[{'content':{'parts':[{'text':json.dumps(value)}]}}]}).encode()
        with patch.dict(provider._USAGE,{},clear=True):
            reply({'text':'مرحبا','panel':'stock'})
            self.assertEqual(chat.gemini('x','demo',2)['panel'],'stock')
            reply({'items':[{'name':'سكر','qty':2,'price':1}]})
            self.assertEqual(chat.gemini('x','demo',2,True),[{'name':'سكر','qty':2}])
            reply({'items':[{'name':'سكر','qty':-1}]})
            self.assertIsNone(chat.gemini('x','demo',2,True))
            self.assertNotIn('fake',http.return_value.request.call_args.args[1])
