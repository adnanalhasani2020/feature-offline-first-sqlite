"""Exercise mobile price review without a running Odoo database."""
from datetime import datetime
import importlib.util
from pathlib import Path
import sys
from types import ModuleType, SimpleNamespace
from unittest import TestCase, mock

class UserError(Exception): pass
class AccessError(Exception): pass

odoo=ModuleType('odoo')
odoo.http=SimpleNamespace(Controller=object, route=lambda *a,**kw:lambda fn:fn)
odoo.Command=mock.Mock()
odoo.fields=SimpleNamespace(Datetime=SimpleNamespace(now=lambda:datetime(2026,12,26,12)))
http=ModuleType('odoo.http')
http.request=mock.Mock()
exceptions=ModuleType('odoo.exceptions')
exceptions.UserError=UserError
exceptions.AccessError=AccessError
with mock.patch.dict(sys.modules,{'odoo':odoo,'odoo.http':http,'odoo.exceptions':exceptions}):
    spec=importlib.util.spec_from_file_location('mobile_sale_under_test',
        Path(__file__).resolve().parents[1]/'matjari_router'/'mobile_sale.py')
    sale=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(sale)

class Unit:
    def __init__(self,id,factor):
        self.id=id
        self.factor=factor
    def _compute_quantity(self,quantity,other,round=False):
        return quantity*self.factor/other.factor
    def _compute_price(self,price,other):
        return price*other.factor/self.factor

class Units(list):
    def filtered(self,predicate):
        return next((u for u in self if predicate(u)),False)

class PricingTests(TestCase):
    def setUp(self):
        self.each=Unit(1,1)
        self.carton=Unit(2,12)
        self.product=SimpleNamespace(id=7,uom_id=self.each,uom_ids=Units([self.each,self.carton]),
            lst_price=10,free_qty=32,is_storable=True,_fields={'uom_ids':True,'free_qty':True})
        self.currency=object()
        self.env=SimpleNamespace(company=SimpleNamespace(id=5,currency_id=self.currency))
        self.partner=object()
        self.pl=mock.Mock()
        self.pl.name='Special'
        self.pl._get_product_price_rule.side_effect=lambda p,q,**kw: (7.5*kw['uom'].factor,42)
        self.model=mock.Mock()
        self.model.search.return_value=[self.product]
        self.rows=[dict(id=7,unit=2,qty=2,gift=False),dict(id=7,unit=1,qty=3,gift=False),
                   dict(id=7,unit=1,qty=5,gift=True)]
        self.patch_products=mock.patch.object(sale,'products',return_value=self.model)
        self.patch_pl=mock.patch.object(sale,'invoice_pricelist',return_value=self.pl)
        self.patch_products.start()
        self.patch_pl.start()
        self.addCleanup(self.patch_products.stop)
        self.addCleanup(self.patch_pl.stop)

    def test_paid_quantity_aggregates_across_units_but_not_gifts(self):
        values,quoted,subtotal,pl=sale.prepare_invoice_lines(self.env,self.partner,self.rows)
        self.assertEqual(subtotal,202.5)
        self.assertIs(pl,self.pl)
        self.assertEqual([r['price'] for r in quoted],[90,7.5,10])
        self.assertEqual([r['base_price'] for r in quoted],[120,10,10])
        self.assertEqual([r['rule_id'] for r in quoted],[42,42,None])
        self.assertEqual([r['discount'] for r in values],[0,0,100])
        self.assertEqual([c.args[1] for c in self.pl._get_product_price_rule.call_args_list],[2.25,27])
        self.assertEqual(self.pl._get_product_price_rule.call_args_list[0].kwargs['uom'].id,2)
        self.assertIn(('company_id','in',[False,5]),self.model.search.call_args.args[0])

    def test_preview_and_save_recompute_and_reject_a_changed_price(self):
        _,quoted,subtotal,_=sale.prepare_invoice_lines(self.env,self.partner,self.rows)
        _,_,again,_=sale.prepare_invoice_lines(self.env,self.partner,quoted,verify_prices=True)
        self.assertEqual(again,subtotal)
        self.pl._get_product_price_rule.side_effect=None
        self.pl._get_product_price_rule.return_value=(11,43)
        with self.assertRaises(UserError):
            sale.prepare_invoice_lines(self.env,self.partner,quoted,verify_prices=True)

    def test_gifts_still_consume_stock_and_invalid_units_are_rejected(self):
        self.product.free_qty=31
        with self.assertRaises(UserError):
            sale.prepare_invoice_lines(self.env,self.partner,self.rows)
        self.product.free_qty=100
        for invalid in [dict(self.rows[0],unit=999),dict(self.rows[0],qty=float('nan')),
                        dict(self.rows[0],gift=1),dict(self.rows[0],unit=True)]:
            with self.assertRaises(UserError):
                sale.prepare_invoice_lines(self.env,self.partner,[invalid])

    def test_disabled_pricelist_keeps_base_price(self):
        with mock.patch.object(sale,'invoice_pricelist',return_value=None):
            _,quoted,subtotal,_=sale.prepare_invoice_lines(self.env,self.partner,self.rows)
        self.assertEqual(subtotal,270)
        self.assertEqual([r['price'] for r in quoted],[120,10,10])

class PricelistScopeTests(TestCase):
    def test_feature_and_currency_are_checked(self):
        currency=object()
        company=SimpleNamespace(id=5,currency_id=currency)
        feature=mock.Mock()
        env=mock.MagicMock()
        env.company=company
        env.__getitem__.return_value=feature
        partner=mock.Mock()
        pl=SimpleNamespace(active=True,company_id=company,currency_id=currency)
        partner.with_company.return_value.property_product_pricelist=pl
        feature._is_feature_enabled.return_value=False
        self.assertIsNone(sale.invoice_pricelist(env,partner))
        partner.with_company.assert_not_called()
        feature._is_feature_enabled.return_value=True
        self.assertIs(sale.invoice_pricelist(env,partner),pl)
        pl.currency_id=object()
        with self.assertRaises(UserError):
            sale.invoice_pricelist(env,partner)
        pl.currency_id=currency
        pl.company_id=object()
        with self.assertRaises(UserError):
            sale.invoice_pricelist(env,partner)
