"""Run without Odoo: exercise the scope gate used before privileged message reads."""
import ast
import pathlib
import unittest

class AccessError(Exception): pass
class ValidationError(Exception): pass

path = pathlib.Path(__file__).resolve().parents[1] / 'server/matjari_router/inbox.py'
tree = ast.parse(path.read_text())
ns = {'AccessError': AccessError, 'ValidationError': ValidationError}
exec(compile(ast.Module(body=[node for node in tree.body if isinstance(node, ast.FunctionDef)
    and node.name in ('ident', 'relationship')], type_ignores=[]), str(path), 'exec'), ns)

class Model:
    def __init__(self, allowed): self.allowed = allowed
    def with_context(self, ctx): return self
    def _chat_account(self, resource, company):
        if (resource, company) not in self.allowed: raise AccessError()
        return resource
    def _chat_scope(self, resource): return self._chat_account(resource, None)

class InboxScopeTest(unittest.TestCase):
    def setUp(self):
        self.env = {'matjari.merchant.account': Model({(1, None), (2, 9)}),
                    'matjari.family.member': Model({(3, None)})}
    def test_directions(self):
        for kind, resource, company in [('merchant', 1, None), ('customer', 2, 9), ('family', 3, None)]:
            self.assertEqual(ns['relationship'](self.env, kind, resource, company)[1], resource)
    def test_cross_scope(self):
        for kind, resource, company in [('merchant', 2, None), ('merchant', 2, 9),
            ('customer', 2, 8), ('family', 3, 9), ('family', 4, None), ('native', 1, None)]:
            with self.assertRaises(AccessError): ns['relationship'](self.env, kind, resource, company)
    def test_invalid_ids(self):
        for value in [True, None, 0, -1, '1', 2147483648]:
            with self.assertRaises(ValidationError): ns['ident'](value)

if __name__ == '__main__': unittest.main()
