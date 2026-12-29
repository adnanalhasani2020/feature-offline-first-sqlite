"""Run project input/privilege checks without a live Odoo database."""
import ast
import re
import unittest
from pathlib import Path
from types import SimpleNamespace

PATH = Path(__file__).resolve().parents[1] / 'server/matjari_router/projects.py'
TREE = ast.parse(PATH.read_text())
NAMES = {'checked_id', 'clean_project', 'valid_request_key', 'eligible_company'}
SCOPE = {'UserError': ValueError, 're': re}
exec(compile(ast.Module(body=[node for node in TREE.body
    if getattr(node, 'name', None) in NAMES or (
        isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == 'ACTIVITIES' for t in node.targets)
    )], type_ignores=[]), str(PATH), 'exec'), SCOPE)


class ProjectPolicyTest(unittest.TestCase):
    def test_strict_project_inputs_and_tokens(self):
        clean = SCOPE['clean_project']
        self.assertEqual(clean(' متجر ', 'retail'), ('متجر', 'retail'))
        for name, activity in [(None, 'retail'), (' ', 'retail'), ('x' * 101, 'retail'),
                               ('x\n', 'retail'), ('x', 'bad'), ('x', [])]:
            with self.assertRaises(ValueError):
                clean(name, activity)
        for value in (True, 0, '1', 1.0, 2147483648):
            with self.assertRaises(ValueError):
                SCOPE['checked_id'](value)
        for token in ('x', 'A' * 32, 'a' * 31, 123):
            with self.assertRaises(ValueError):
                SCOPE['valid_request_key'](token)
        self.assertEqual(SCOPE['valid_request_key']('a' * 32), 'a' * 32)

    def test_company_link_needs_existing_owner_access_and_reviewer_scope(self):
        eligible = SCOPE['eligible_company']
        owner = SimpleNamespace(id=14, active=True, _is_internal=lambda: True,
            company_ids=SimpleNamespace(ids=[10]), has_group=lambda _: False)
        reviewer = SimpleNamespace(company_ids=SimpleNamespace(ids=[10]))
        company = SimpleNamespace(id=10, active=True, _fields={'matjari_account_manager_ids': True},
                                  matjari_account_manager_ids=SimpleNamespace(ids=[14]))
        self.assertTrue(eligible(owner, company, reviewer))
        for obj, field, value in [
            (owner, 'active', False), (owner, '_is_internal', lambda: False),
            (owner, 'company_ids', SimpleNamespace(ids=[11])),
            (reviewer, 'company_ids', SimpleNamespace(ids=[11])),
            (company, 'active', False), (company, 'matjari_account_manager_ids', SimpleNamespace(ids=[15])),
            (company, '_fields', {}),
        ]:
            old = getattr(obj, field)
            setattr(obj, field, value)
            self.assertFalse(eligible(owner, company, reviewer))
            setattr(obj, field, old)

    def test_no_public_methods_or_unrestricted_acl(self):
        controller = next(node for node in TREE.body if getattr(node, 'name', '') == 'ProjectAPI')
        for method in controller.body:
            for decorator in method.decorator_list:
                if isinstance(decorator, ast.Call):
                    keywords = {key.arg: ast.literal_eval(key.value) for key in decorator.keywords}
                    self.assertEqual(keywords['auth'], 'user')
                    self.assertEqual(keywords['methods'], ['POST'])
            self.assertNotIn('owner', [arg.arg for arg in method.args.args])
        model = next(node for node in TREE.body if getattr(node, 'name', '') == 'ProjectOnboarding')
        self.assertTrue(all(node.name.startswith('_') for node in model.body if isinstance(node, ast.FunctionDef)))
        self.assertNotIn('matjari.project.onboarding', (PATH.parent / 'security/ir.access.csv').read_text()
                         if (PATH.parent / 'security/ir.access.csv').exists() else '')


if __name__ == '__main__':
    unittest.main()
