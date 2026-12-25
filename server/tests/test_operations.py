"""Controller unit tests with stub Odoo; no live accounting database is touched."""
import importlib.util
import sys
from pathlib import Path
from types import ModuleType, SimpleNamespace
from unittest import TestCase, mock

class UserError(Exception):
    pass

class AccessError(Exception):
    pass

odoo = ModuleType('odoo')
odoo.http = SimpleNamespace(Controller=object, route=lambda *a, **kw: lambda f: f)
exceptions = ModuleType('odoo.exceptions')
exceptions.UserError = UserError
exceptions.AccessError = AccessError
package = ModuleType('_operations_test')
package.__path__ = []
sale = ModuleType('_operations_test.mobile_sale')
sale.scope = mock.Mock()
with mock.patch.dict(sys.modules, {'odoo':odoo,'odoo.exceptions':exceptions,
        '_operations_test':package,'_operations_test.mobile_sale':sale}):
    spec = importlib.util.spec_from_file_location('_operations_test.operations',
        Path(__file__).resolve().parents[1]/'matjari_router'/'operations.py')
    operations = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(operations)

class OperationsTests(TestCase):
    def test_invalid_company_and_period(self):
        for company in (None,True,0,-1,'2'):
            with self.assertRaises(AccessError):
                operations.company_env(company)
        for start,end in [('2026-12-31','2026-01-01'),('2025-01-01','2026-12-31'),('2026-01-99','2026-02-01')]:
            with self.assertRaises(UserError):
                operations.period(start,end)
        self.assertEqual(str(operations.period('2026-12-01','2026-12-25')[0]),'2026-12-01')

    def test_sales_report_separates_currency_and_refunds(self):
        usd = SimpleNamespace(id=1,name='USD')
        yer = SimpleNamespace(id=2,name='YER')
        model = mock.Mock()
        model._read_group.return_value = [(usd,'out_invoice',120,100,2),
            (usd,'out_refund',12,10,1),(yer,'out_invoice',3000,3000,1)]
        with mock.patch.object(operations,'company_env',return_value=object()), \
             mock.patch.object(operations,'reader',return_value=model):
            report=operations.Operations().sales_report(5,'2026-12-01','2026-12-25')
        domain=model._read_group.call_args.args[0]
        self.assertIn(('company_id','=',5),domain)
        self.assertIn(('state','=','posted'),domain)
        self.assertEqual(report['company_id'],5)
        rows={r['currency']:r for r in report['rows']}
        self.assertEqual(rows['USD']['sales']-rows['USD']['refunds'],108)
        self.assertEqual(rows['YER']['refunds'],0)

    def test_ledger_total_ignores_pagination_and_excludes_drafts(self):
        model=mock.Mock()
        model._read_group.return_value=[(100,30,3)]
        model.search.return_value=[]
        env=SimpleNamespace(company=SimpleNamespace(currency_id=SimpleNamespace(name='YER')))
        with mock.patch.object(operations,'company_env',return_value=env), \
             mock.patch.object(operations,'reader',return_value=model):
            result=operations.Operations().ledger(5,'expense','2026-12-01','2026-12-25',before_id=12)
        totals_domain=model._read_group.call_args.args[0]
        page_domain=model.search.call_args.args[0]
        self.assertNotIn(('id','<',12),totals_domain)
        self.assertIn(('parent_state','=','posted'),totals_domain)
        self.assertIn(('company_id','=',5),page_domain)
        self.assertIn(('id','<',12),page_domain)
        self.assertEqual(result['debit']-result['credit'],70)
