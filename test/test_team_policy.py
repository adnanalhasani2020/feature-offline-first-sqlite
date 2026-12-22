import ast
from pathlib import Path
from types import SimpleNamespace
import unittest

source = Path(__file__).resolve().parents[1] / 'server/matjari_router/team.py'
tree = ast.parse(source.read_text())
policy = { 'AccessError': PermissionError }
exec(compile(ast.Module(body=[n for n in tree.body if isinstance(n, ast.FunctionDef)],
                        type_ignores=[]), str(source), 'exec'), policy)
transition = policy['transition']


class TeamPolicy(unittest.TestCase):
    def test_consent(self):
        for action, state in [('accept','active'), ('decline','declined')]:
            self.assertEqual(transition('pending', action, False, False, False), state)
            self.assertIsNone(transition('pending', action, True, False, False))

    def test_role(self):
        for state in ['pending', 'active']:
            self.assertEqual(transition(state, 'revoke', True, False, False), 'revoked')
            self.assertIsNone(transition(state, 'revoke', False, True, False))
        self.assertEqual(transition('active','leave',False,False,False), 'left')

    def test_finish_permission(self):
        self.assertIsNone(transition('active','finish',False,False,False))
        self.assertEqual(transition('active','finish',False,True,False), 'done')
        self.assertIsNone(transition('pending','finish',False,True,False))

    def test_closed_and_expired(self):
        for state in ['revoked','declined','done','left','expired','pending','active']:
            for manager in [True, False]:
                for action in ['accept','decline','revoke','leave','finish']:
                    self.assertIsNone(transition(state, action, manager, True,
                                                 state in ('pending','active')))

    def test_company(self):
        user = SimpleNamespace(has_group=lambda g: True, company_ids=SimpleNamespace(ids=[1]))
        env = SimpleNamespace(user=user)
        check = policy['check_manager']
        check(env, 1)
        for value in [True, 2, '1', None]:
            self.assertRaises(PermissionError, check, env, value)
        user.has_group = lambda g: False
        self.assertRaises(PermissionError, check, env, 1)
