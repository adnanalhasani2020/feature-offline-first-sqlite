import ast
from pathlib import Path
from types import SimpleNamespace
import unittest

source = Path(__file__).resolve().parents[1] / 'server/matjari_router/work.py'
tree = ast.parse(source.read_text())
policy = {'UserError': ValueError}
exec(compile(ast.Module(body=[n for n in tree.body if isinstance(n, ast.FunctionDef)],
                        type_ignores=[]), str(source), 'exec'), policy)


class NativeWork(unittest.TestCase):
    def test_company(self):
        for team in (True, False):
            domain = policy['task_domain'](3, 7, team)
            self.assertIn(('company_id', '=', 3), domain)
            self.assertIn(('project_id.company_id', '=', 3), domain)
            self.assertIn(('is_closed', '=', False), domain)
            self.assertEqual(('user_ids', 'in', [7]) in domain, not team)

    def test_finish(self):
        for ids, allowed in [([7], True), ([7, 8], False), ([8], False), ([], False)]:
            record = SimpleNamespace(user_ids=SimpleNamespace(ids=ids), state='01_in_progress',
                                     is_closed=False, has_access=lambda mode: mode == 'write')
            self.assertEqual(policy['can_finish'](record, 7), allowed)
            record.state = '04_waiting_normal'
            self.assertFalse(policy['can_finish'](record, 7))

    def test_read_only(self):
        record = SimpleNamespace(user_ids=SimpleNamespace(ids=[7]), state='01_in_progress',
                                 is_closed=False, has_access=lambda mode: False)
        self.assertFalse(policy['can_finish'](record, 7))

    def test_assignment(self):
        values = policy['assignment_values']
        self.assertEqual(values(' A ', 1, 2, 3), dict(name='A', project_id=2, company_id=3))
        for invalid in [True, None, '4', -1, 0]:
            self.assertRaises(ValueError, values, 'A', invalid, 2, 3)
        self.assertRaises(ValueError, values, ' ', 1, 2, 3)

    def test_no_bypass_or_shadow_task(self):
        self.assertNotIn('.sudo(', source.read_text())
        self.assertNotIn('matjari.team.invite', source.read_text())
