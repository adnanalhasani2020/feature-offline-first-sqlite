"""Run without Odoo: exercise the scope gate used before privileged message reads."""
import ast
import pathlib
import unittest
from types import SimpleNamespace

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

class InboxActionScopeTest(unittest.TestCase):
    def setUp(self):
        controller = next(node for node in tree.body if isinstance(node, ast.ClassDef) and node.name == 'Inbox')
        action = next(node for node in controller.body if isinstance(node, ast.FunctionDef) and node.name == 'actions')
        action.decorator_list = []
        self.ctx = dict(ns, request=SimpleNamespace(env={}), UserError=ValidationError)
        exec(compile(ast.Module(body=[action], type_ignores=[]), str(path), 'exec'), self.ctx)
    def test_relationship_checked_before_optional_actions(self):
        called = []
        def deny(env, kind, resource, company):
            called.append((kind, resource, company))
            raise AccessError()
        self.ctx['relationship'] = deny
        with self.assertRaises(AccessError):
            self.ctx['actions'](None, 'customer', 9, 3)
        self.assertEqual(called, [('customer', 9, 3)])
    def test_native_company_rejected(self):
        with self.assertRaises(AccessError):
            self.ctx['actions'](None, 'native', 9, 3)
    def test_invoice_partner_comes_from_relationship(self):
        class Installed:
            def sudo(self): return self
            def search_count(self, domain): return 0
        class Moves:
            def has_access(self, mode): return mode == 'create'
        self.ctx['request'].env = {'ir.module.module': Installed()}
        self.ctx['relationship'] = lambda *args: (object(), SimpleNamespace(partner_id=SimpleNamespace(id=48)))
        self.ctx['company_env'] = lambda company: {'account.move': Moves()}
        self.ctx['invoice_partner'] = lambda scoped, pid: SimpleNamespace(id=pid)
        result = self.ctx['actions'](None, 'customer', 9, 3)
        self.assertEqual(result['invoice_partner'], 48)
        self.assertEqual(result['actions'], ['new_invoice'])

class InboxDirectorySearchTest(unittest.TestCase):
    def setUp(self):
        controller = next(node for node in tree.body if isinstance(node, ast.ClassDef) and node.name == 'Inbox')
        method = next(node for node in controller.body if isinstance(node, ast.FunctionDef) and node.name == 'directory')
        method.decorator_list = []
        self.ctx = dict(ns, request=SimpleNamespace(env={}))
        exec(compile(ast.Module(body=[method], type_ignores=[]), str(path), 'exec'), self.ctx)

    def test_query_validation(self):
        for query in (None, 1, 'x'*101):
            with self.assertRaises(ValidationError):
                self.ctx['directory'](None, 'supplier', 4, query=query)

    def test_supplier_search_uses_scoped_operation(self):
        calls = []
        class Operations:
            def suppliers(self, company, **kwargs):
                calls.append((company, kwargs))
                return {'rows': [{'id': 9, 'name': 'supplier', 'phone': 'private'}], 'next_before_id': 8}
        self.ctx['Operations'] = Operations
        result = self.ctx['directory'](None, 'supplier', 4, 10, query=' test ')
        self.assertEqual(calls, [(4, {'query': 'test', 'before_id': 10})])
        self.assertNotIn('phone', result['rows'][0])
        self.assertEqual(result['next'], 8)

    def test_customer_search_checks_relationship(self):
        calls = []
        class Accounts:
            def with_context(self, ctx): return self
            def _list(self, **kwargs):
                calls.append(kwargs)
                return {'rows': [{'id': 9, 'customer': 'private'}], 'next_before_id': None}
        self.ctx['request'].env = {'matjari.merchant.account': Accounts()}
        def deny(*args): raise AccessError()
        self.ctx['relationship'] = deny
        result = self.ctx['directory'](None, 'customer', 4, query=' test ')
        self.assertEqual(calls, [{'company_id': 4, 'before_id': None, 'state': 'active', 'query': 'test'}])
        self.assertEqual(result['rows'], [])

if __name__ == '__main__': unittest.main()
