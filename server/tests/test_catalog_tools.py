from datetime import datetime
import importlib.util
from pathlib import Path
import sys
from types import ModuleType, SimpleNamespace
from unittest import TestCase,mock

class UserError(Exception): pass
class AccessError(Exception): pass
odo=ModuleType('odoo')
odo.http=SimpleNamespace(Controller=object,route=lambda *a,**kw:lambda fn:fn)
odo.fields=mock.Mock()
exc=ModuleType('odoo.exceptions')
exc.UserError=UserError
exc.AccessError=AccessError
pkg=ModuleType('_catalog_tools_test')
pkg.__path__=[]
ops=ModuleType('_catalog_tools_test.operations')
for key in ('company_env','reader','resource_id','query_args'):
    setattr(ops,key,mock.Mock())
edit=ModuleType('_catalog_tools_test.edit_data')
edit.digest=mock.Mock()
edit.numeric=lambda x:x
from datetime import date
edit.check_date=date.fromisoformat
edit.assert_write=mock.Mock()
with mock.patch.dict(sys.modules,{'odoo':odo,'odoo.exceptions':exc,'_catalog_tools_test':pkg,
    '_catalog_tools_test.operations':ops,'_catalog_tools_test.edit_data':edit}):
    spec=importlib.util.spec_from_file_location('_catalog_tools_test.catalog_tools',
        Path(__file__).resolve().parents[1]/'matjari_router'/'catalog_tools.py')
    tools=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(tools)

class CatalogTests(TestCase):
    def test_offer_dates_use_merchant_timezone_and_inclusive_end(self):
        env=SimpleNamespace(user=SimpleNamespace(tz='Asia/Aden'))
        a,b=tools.boundaries(env,'2026-12-25','2026-12-25')
        self.assertEqual(a,datetime(2026,12,24,21))
        self.assertEqual(b,datetime(2026,12,25,20,59,59))
        self.assertEqual(tools.day(env,b),'2026-12-25')
        for start,end in [('2026-12-25','2026-12-24'),('2025-01-01','2026-12-31')]:
            with self.assertRaises(UserError):
                tools.boundaries(env,start,end)

    def test_owned_products_and_stock_scope(self):
        self.assertEqual(tools.product_domain(5,owned=True),[('company_id','=',5)])
        self.assertIn(('company_id','in',(False,5)),tools.product_domain(5,stock=True))
        self.assertIn(('is_storable','=',True),tools.product_domain(5,stock=True))

    def test_bad_barcodes_rejected_before_record_write(self):
        with mock.patch.object(tools,'company_env',return_value=object()),mock.patch.object(tools,'product_record') as find:
            with self.assertRaises(UserError):
                tools.CatalogTools().save_barcode(1,2,'ok','a b','rev')
            find.assert_not_called()

    def test_company_pricelist_lookup_excludes_shared_and_archived(self):
        env=SimpleNamespace(company=SimpleNamespace(id=7))
        model=mock.Mock()
        model.search.return_value=object()
        with mock.patch.object(tools,'reader',return_value=model),mock.patch.object(tools,'resource_id',return_value=9):
            tools.pricelist(env,9)
        domain=model.search.call_args.args[0]
        self.assertIn(('company_id','=',7),domain)
        self.assertIn(('active','=',True),domain)
