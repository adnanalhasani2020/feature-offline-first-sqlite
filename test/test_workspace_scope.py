import ast
from pathlib import Path
from types import SimpleNamespace
import unittest


class WorkspaceTest(unittest.TestCase):
    def setUp(self):
        path = Path(__file__).resolve().parents[1] / 'server/matjari_router/mobile_sale.py'
        tree = ast.parse(path.read_text())
        scope = next(n for n in tree.body if getattr(n, 'name', '') == 'scope')
        self.user = SimpleNamespace(company_ids=SimpleNamespace(ids=[1, 2]), has_group=lambda g: True)
        class Env:
            context = {'allowed_company_ids': [1, 2], 'lang': 'ar'}
            company = SimpleNamespace(id=1)
            def __call__(self, context):
                return context
        env = Env()
        env.user = self.user
        ns = dict(request=SimpleNamespace(env=env), AccessError=PermissionError)
        exec(compile(ast.Module(body=[scope], type_ignores=[]), str(path), 'exec'), ns)
        self.scope = ns['scope']

    def test_isolation(self):
        self.assertEqual(self.scope(2), {'allowed_company_ids': [2], 'lang': 'ar'})
        self.assertEqual(self.scope()['allowed_company_ids'], [1])

    def test_revocation(self):
        for invalid in (3, True, '1', 1.0, 0):
            self.assertRaises(PermissionError, self.scope, invalid)
        self.user.company_ids.ids.remove(2)
        self.assertRaises(PermissionError, self.scope, 2)

    def test_portal(self):
        self.user.has_group = lambda g: False
        self.assertRaises(PermissionError, self.scope, 1)


if __name__ == '__main__':
    unittest.main()
