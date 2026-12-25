from datetime import date
import importlib.util
import sys
from pathlib import Path
from types import ModuleType, SimpleNamespace
from unittest import TestCase, mock

class UserError(Exception): pass
class AccessError(Exception): pass

odo = ModuleType('odoo')
odo.http = SimpleNamespace(Controller=object, route=lambda *a, **kw: lambda f:f)
odo.Command = mock.Mock()
odo.fields = mock.Mock()
http = ModuleType('odoo.http')
http.request = mock.Mock()
exc = ModuleType('odoo.exceptions')
exc.UserError = UserError
exc.AccessError = AccessError
pkg = ModuleType('_edit_data_test')
pkg.__path__=[]
ops = ModuleType('_edit_data_test.operations')
for key in ('company_env','reader','resource_id','query_args','document_model'):
    setattr(ops,key,mock.Mock())
with mock.patch.dict(sys.modules,{'odoo':odo,'odoo.http':http,'odoo.exceptions':exc,
    '_edit_data_test':pkg,'_edit_data_test.operations':ops}):
    spec=importlib.util.spec_from_file_location('_edit_data_test.edit_data',
        Path(__file__).resolve().parents[1]/'matjari_router'/'edit_data.py')
    edit=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(edit)

class DraftEditorTests(TestCase):
    def test_strict_fields(self):
        self.assertEqual(edit.clean({'name':' مورّد '},('name',),('name',)),{'name':'مورّد'})
        for values in ({'name':'x','company_id':3},{'name':''},{'name':False}):
            with self.assertRaises(UserError):
                edit.clean(values,('name',),('name',))

    def test_reject_invalid_amounts_and_dates(self):
        for n in (True,-1,float('nan'),float('inf'),'10',0):
            with self.assertRaises(UserError):
                edit.numeric(n,positive=True)
        self.assertEqual(edit.numeric(0),0)
        self.assertEqual(edit.check_date('2026-12-25'),date(2026,12,25))
        with self.assertRaises(UserError):
            edit.check_date('2026-02-30')

    def test_idempotency_marker_and_lock(self):
        env=SimpleNamespace(company=SimpleNamespace(id=7),uid=3,cr=mock.Mock())
        marker=edit.make_marker(env,'MOB-PUR-','a'*32)
        self.assertEqual(marker,'MOB-PUR-7-3-'+'a'*32)
        env.cr.execute.assert_called_once_with('SELECT pg_advisory_xact_lock(hashtext(%s))',[marker])
        with self.assertRaises(UserError):
            edit.make_marker(env,'MOB-PUR-','bad')

    def test_reject_posted_or_foreign_draft(self):
        currency=object()
        company=SimpleNamespace(id=5,currency_id=currency)
        for state,origin in [('posted','MOB-PUR-5-x'),('draft','MOB-PUR-8-x'),('draft','OTHER')]:
            move=SimpleNamespace(currency_id=currency,company_id=company,state=state,origin=origin)
            with self.assertRaises(AccessError):
                edit.document_guard(move,'purchase')

    def test_revision_changes_with_values(self):
        self.assertNotEqual(edit.digest({'city':'أ'}),edit.digest({'city':'ب'}))
        self.assertEqual(edit.digest({'a':1,'b':2}),edit.digest({'b':2,'a':1}))
