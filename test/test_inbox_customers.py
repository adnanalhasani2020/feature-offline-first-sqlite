"""Run the router's actual creation and lookup logic against scoped fakes."""
import ast
import base64
import unittest
from pathlib import Path
from types import SimpleNamespace


class Denied(Exception):
    pass


class Partners:
    def __init__(self):
        self.created = []
        self.env = SimpleNamespace(cr=SimpleNamespace(execute=lambda *args: None))

    def has_access(self, action):
        return action == 'create'

    def search(self, domain, limit):
        self.domain = domain
        return None

    def search_count(self, domain, limit):
        return 0

    def create(self, values):
        self.created.append(values)
        return SimpleNamespace(id=13, name=values['name'])


class Customers(unittest.TestCase):
    def setUp(self):
        path = Path(__file__).resolve().parents[1] / 'server/matjari_router/inbox.py'
        tree = ast.parse(path.read_text())
        methods = [n for n in ast.walk(tree) if isinstance(n, ast.FunctionDef)
                   and n.name in ('customer_fields', 'create_customer', 'customer_domain', 'local_customer', 'ident')]
        for method in methods:
            method.decorator_list = []
        self.partners = Partners()
        def allowed(company):
            if company != 9:
                raise Denied()
            return self.partners
        ns = dict(ValidationError=ValueError, AccessError=Denied, base64=base64, contact_scope=allowed)
        exec(compile(ast.Module(body=methods, type_ignores=[]), str(path), 'exec'), ns)
        self.save = ns['create_customer']

    def test_no_platform_account_or_financial_entry_created(self):
        self.assertEqual(self.save(None, 9, '  أحمد  ', number='A1')['id'], 13)
        self.assertEqual(self.partners.created, [dict(company_id=9, name='أحمد', ref='A1',
            customer_rank=1, parent_id=False, type='contact')])

    def test_bad_input(self):
        for kwargs in [dict(name=' '), dict(name='a', phone=4), dict(name='b', number='x'*41),
                       dict(name='c', photo='not-an-image'), dict(name='d', parent=True)]:
            with self.assertRaises(ValueError):
                self.save(None, 9, **kwargs)
        self.assertFalse(self.partners.created)

    def test_store_and_parent_are_checked(self):
        with self.assertRaises(Denied):
            self.save(None, 10, 'X')
        with self.assertRaises(Denied):
            self.save(None, 9, 'X', parent=7)
        self.assertIn(('company_id', '=', 9), self.partners.domain)
        self.assertIn(('user_ids', '=', False), self.partners.domain)
        self.assertFalse(self.partners.created)

    def test_duplicate_or_missing_permission(self):
        self.partners.search_count = lambda *a, **kw: 1
        with self.assertRaises(ValueError):
            self.save(None, 9, 'X', number='A1')
        self.partners.has_access = lambda action: False
        with self.assertRaises(Denied):
            self.save(None, 9, 'X')
        self.assertFalse(self.partners.created)
