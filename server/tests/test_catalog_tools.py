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

    def test_missing_barcode_filter_keeps_owned_company_scope(self):
        with mock.patch.object(tools,'company_env',return_value=object()), \
             mock.patch.object(tools,'query_args',return_value=''), \
             mock.patch.object(tools,'reader'), \
             mock.patch.object(tools,'page',return_value=([],None)) as page:
            data=tools.CatalogTools().products(7,kind='barcode',missing_barcode=True)
            self.assertEqual(data['company_id'],7)
            self.assertEqual(page.call_args.args[1],[('company_id','=',7),('barcode','=',False)])
            with self.assertRaises(UserError):
                tools.CatalogTools().products(7,kind='sale',missing_barcode=True)
            with self.assertRaises(UserError):
                tools.CatalogTools().products(7,kind='barcode',missing_barcode='true')

    def test_preview_uses_native_price_currency_rounding_and_requested_quantity(self):
        pl=mock.Mock()
        pl.id=8
        pl.currency_id.name='YER'
        pl.currency_id.round.side_effect=lambda total:round(total,2)
        pl._get_product_price_rule.return_value=(9.125,2)
        product=SimpleNamespace(id=3,uom_id=SimpleNamespace(name='حبة'))
        env=SimpleNamespace(user=SimpleNamespace(tz='Asia/Aden'))
        with mock.patch.object(tools,'company_env',return_value=env), \
             mock.patch.object(tools,'pricelist',return_value=pl), \
             mock.patch.object(tools,'product_record',return_value=product), \
             mock.patch.object(tools,'numeric',side_effect=lambda value,**kwargs:value), \
             mock.patch.object(tools,'unit_quantity',return_value=3) as quantity:
            result=tools.CatalogTools().preview_price(7,8,3,3,'2026-12-26')
            quantity.assert_called_once_with(env,3)
            pl.currency_id.round.assert_called_once_with(27.375)
            self.assertEqual(result['subtotal'],27.38)
            self.assertEqual(result['quantity'],3)
            self.assertEqual(result['day'],'2026-12-26')
            self.assertEqual(result['rule_id'],2)
            self.assertEqual(result['company_id'],7)

    def test_period_status_uses_one_server_time_and_keeps_revision_independent(self):
        env=SimpleNamespace(user=SimpleNamespace(tz='UTC'))
        item=mock.Mock()
        item.date_start=datetime(2026,12,26,10)
        item.date_end=datetime(2026,12,26,20)
        with mock.patch.object(tools,'editable_rule',return_value=True), \
             mock.patch.object(tools,'digest',return_value='revision'), \
             mock.patch.object(tools.fields.Datetime,'now') as clock:
            for now,status in [(datetime(2026,12,26,9),'upcoming'),
                               (datetime(2026,12,26,20),'current'),
                               (datetime(2026,12,26,21),'expired')]:
                clock.reset_mock()
                clock.return_value=now
                result=tools.rule_row(item,env)
                clock.assert_called_once_with()
                self.assertEqual(result['period_status'],status)
                self.assertEqual(result['active_now'],status=='current')
                self.assertEqual(result['revision'],'revision')
