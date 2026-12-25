from pathlib import Path
import importlib.util
import sys
from types import ModuleType, SimpleNamespace
from unittest import TestCase,mock

class UserError(Exception): pass
class AccessError(Exception): pass
odoo=ModuleType('odoo')
odoo.http=SimpleNamespace(Controller=object,route=lambda *a,**kw:lambda f:f)
odoo.Command=mock.Mock()
odoo.fields=mock.Mock()
odoo.models=SimpleNamespace(Model=object,Constraint=lambda *a:None)
odoo.api=SimpleNamespace(model=lambda f:f,model_create_multi=lambda f:f)
errors=ModuleType('odoo.exceptions')
errors.AccessError=AccessError
errors.UserError=UserError
package=ModuleType('_cash_test')
package.__path__=[]
ops=ModuleType('_cash_test.operations')
ops.company_env=mock.Mock()
ops.reader=mock.Mock()
ops.resource_id=lambda x:x
ops.query_args=mock.Mock()
ops.cash_journal_domain=lambda c:[('company_id','=',c)]
ops.INCOME=('income',)
ops.EXPENSE=('expense',)
edit=ModuleType('_cash_test.edit_data')
edit.digest=lambda v:'revision'
edit.numeric=lambda x,positive=False:x
edit.check_date=mock.Mock()
edit.make_marker=mock.Mock()
edit.lock_record=mock.Mock()
edit.assert_write=mock.Mock()
root=Path(__file__).resolve().parents[1]/'matjari_router'
with mock.patch.dict(sys.modules,{'odoo':odoo,'odoo.exceptions':errors,'_cash_test':package,
    '_cash_test.operations':ops,'_cash_test.edit_data':edit}):
    spec=importlib.util.spec_from_file_location('_cash_test.cash_flow',root/'cash_flow.py')
    flow=importlib.util.module_from_spec(spec)
    sys.modules[spec.name]=flow
    spec.loader.exec_module(flow)
    spec=importlib.util.spec_from_file_location('_cash_test.cash_count_model',root/'cash_count_model.py')
    counts=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(counts)

class CashTests(TestCase):
    def test_cash_income_and_expense_are_balanced(self):
        currency=SimpleNamespace(round=lambda x:round(x,2))
        env=SimpleNamespace(company=SimpleNamespace(currency_id=currency))
        account=SimpleNamespace(id=35)
        journal=SimpleNamespace(default_account_id=SimpleNamespace(id=10))
        for direction in ('income','expense'):
            cash,other=flow.new_values(env,journal,account,direction,12.345,'test')
            self.assertEqual(cash['debit']+other['debit'],cash['credit']+other['credit'])
            if direction=='income':
                self.assertGreater(cash['debit'],0)
            else:
                self.assertGreater(cash['credit'],0)
        with self.assertRaises(UserError):
            flow.new_values(env,journal,account,'income',0.001,'test')

    def test_no_post_without_explicit_confirmation(self):
        for flag in (False,None,1,'yes'):
            with self.assertRaises(UserError):
                flow.CashFlow().post(4,18,'revision',flag)

    def test_expected_count_uses_opening_physical_plus_book_delta(self):
        company=SimpleNamespace(id=4)
        journal=SimpleNamespace(id=3,default_account_id=SimpleNamespace(id=10))
        record=SimpleNamespace(company_id=company,env=SimpleNamespace(company=company),state='open',
            journal_id=journal,account_id=journal.default_account_id,opening_amount=500,opening_book=480,
            currency_id=SimpleNamespace(round=lambda x:round(x,2)),id=1,
            ensure_one=mock.Mock(),check_access=mock.Mock(),_journal=mock.Mock(return_value=journal),
            _book=mock.Mock(return_value=620))
        result=counts.MatjariCashCount._snapshot(record)
        self.assertEqual(result['book'],620)
        self.assertEqual(result['expected'],640)
        self.assertEqual(result['revision'],'revision')

    def test_closed_count_blocks_snapshot_and_direct_write(self):
        record=SimpleNamespace(ensure_one=mock.Mock(),check_access=mock.Mock(),state='closed',
            company_id=1,env=SimpleNamespace(company=1))
        with self.assertRaises(AccessError):
            counts.MatjariCashCount._snapshot(record)
        with self.assertRaises(AccessError):
            counts.MatjariCashCount.write(record,{'difference':0})
        with self.assertRaises(AccessError):
            counts.MatjariCashCount.unlink(record)
