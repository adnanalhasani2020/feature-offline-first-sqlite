"""Offline checks: no live provider requests."""
import ast
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest.mock import Mock

source = Path(__file__).resolve().parents[1] / 'server/matjari_router/whatsapp.py'
nodes = ast.parse(source.read_text()).body
class Base:
    def _check_credentials(self, credential, env):
        return env
ns = dict(models=SimpleNamespace(Model=Base), AccessDenied=PermissionError,
          requests=Mock(), os=SimpleNamespace(environ={}))
ns['os'].path = SimpleNamespace(exists=lambda path: False)
exec(compile(ast.Module(body=[n for n in nodes if isinstance(n, (ast.FunctionDef, ast.Assign))
             or isinstance(n, ast.ClassDef) and n.name == 'Users'
             or isinstance(n, ast.Import) and n.names[0].name in ('hashlib','hmac','re')],
             type_ignores=[]), str(source), 'exec'), ns)


class WhatsAppTests(unittest.TestCase):
    def test_credentials(self):
        user = ns['Users']()
        self.assertEqual(user._check_credentials({'type':'password'}, 123), 123)
        user.id, user.active, user._is_public = 5, True, lambda: False
        data = dict(type='matjari_whatsapp', proof=True, uid=5)
        self.assertRaises(PermissionError, user._check_credentials, data, {})
        data['proof'] = ns['_PROOF']
        self.assertEqual(user._check_credentials(data, {})['mfa'], 'default')
        data['uid'] = 7
        self.assertRaises(PermissionError, user._check_credentials, data, {})

    def test_expiry_replay_and_session(self):
        flow = SimpleNamespace(stage='new', expires=500, attempts=0,
                               sid='meta:ip:' + ns['digest']('session','012345'))
        ok = ns['matches']
        self.assertTrue(ok(flow,'session','012345',499))
        self.assertFalse(ok(flow,'session','012345',500))
        self.assertFalse(ok(flow,'other','012345',100))
        self.assertFalse(ok(flow,'session','12345',100))
        flow.attempts = 5
        self.assertFalse(ok(flow,'session','012345',100))
        flow.attempts, flow.stage = 0, 'done'
        self.assertFalse(ok(flow,'session','012345',100))

    def test_meta(self):
        config = ns['os'].environ
        config.clear()
        self.assertEqual(ns['send']('+123456789','012345'), 'configuration')
        config.update(MATJARI_WA_TOKEN='test', MATJARI_WA_PHONE_ID='123456', MATJARI_WA_VERSION='v23.0')
        post = ns['requests'].post
        post.return_value.status_code = 200
        post.return_value.json.return_value = {'messages':[{'id':'fake'}]}
        self.assertEqual(ns['send']('+123456789','012345'), 'sent')
        body = post.call_args.kwargs['json']
        self.assertEqual(body['to'], '123456789')
        self.assertNotIn('messaging_account_id', body)
        self.assertEqual([c['parameters'][0]['text'] for c in body['template']['components']],
                         ['012345','012345'])
        post.return_value.status_code = 403
        self.assertEqual(ns['send']('+123456789','012345'), 'delivery')

    def test_messaging_account(self):
        config = ns['os'].environ
        config.clear()
        config.update(MATJARI_WA_TOKEN='test', MATJARI_WA_PHONE_ID='123456',
                      MATJARI_WA_VERSION='v24.0', MATJARI_WA_MESSAGING_ACCOUNT_ID='987654')
        post = ns['requests'].post
        post.return_value.status_code = 200
        post.return_value.json.return_value = {'messages':[{'id':'fake'}]}
        self.assertEqual(ns['send']('+123456789','012345'), 'sent')
        self.assertEqual(post.call_args.kwargs['json']['messaging_account_id'], '987654')
        for invalid in ('wrong', '123', None, 987654):
            config['MATJARI_WA_MESSAGING_ACCOUNT_ID'] = invalid
            post.reset_mock()
            self.assertEqual(ns['send']('+123456789','012345'), 'configuration')
            post.assert_not_called()
        config.clear()

    def test_purpose(self):
        ns['request'] = SimpleNamespace(db='db', session=SimpleNamespace(uid=None),
            httprequest=SimpleNamespace(headers={'X-Matjari':'mobile'}))
        valid = ns['valid_request']
        self.assertTrue(valid('db','login'))
        self.assertFalse(valid('db','password'))
        self.assertFalse(valid('other','signup'))
        ns['request'].session.uid = 9
        self.assertFalse(valid('db','login'))
        self.assertTrue(valid('db','link'))
