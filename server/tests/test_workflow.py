"""Workflow security tests using lightweight Odoo stubs; no live data."""
from pathlib import Path
import importlib.util
import sys
from types import ModuleType, SimpleNamespace
from unittest import TestCase, mock

class UserError(Exception): pass
class AccessError(Exception): pass

odo=ModuleType('odoo')
odo.http=SimpleNamespace(Controller=object,route=lambda *a,**kw:lambda f:f)
odo.Command=SimpleNamespace(update=lambda i,v:('update',i,v),create=lambda v:('create',v),delete=lambda i:('delete',i))
exc=ModuleType('odoo.exceptions')
exc.UserError=UserError
exc.AccessError=AccessError
pkg=ModuleType('_workflow_test')
pkg.__path__=[]
ops=ModuleType('_workflow_test.operations')
ops.company_env=mock.Mock()
ops.reader=mock.Mock()
ops.resource_id=lambda v:v if type(v) is int and v>0 else (_ for _ in ()).throw(UserError())
ops.document_model=mock.Mock()
edit=ModuleType('_workflow_test.edit_data')
edit.digest=mock.Mock()
edit.numeric=lambda v,positive=False:v
edit.lock_record=mock.Mock()
edit.assert_write=mock.Mock()
edit.document_payload=mock.Mock()
sale=ModuleType('_workflow_test.mobile_sale')
sale.products=mock.Mock()
with mock.patch.dict(sys.modules,{'odoo':odo,'odoo.exceptions':exc,'_workflow_test':pkg,
        '_workflow_test.operations':ops,'_workflow_test.edit_data':edit,'_workflow_test.mobile_sale':sale}):
    spec=importlib.util.spec_from_file_location('_workflow_test.workflow',
        Path(__file__).resolve().parents[1]/'matjari_router'/'workflow.py')
    workflow=importlib.util.module_from_spec(spec)
    spec.loader.exec_module(workflow)

class WorkflowTests(TestCase):
    def test_requires_explicit_confirmation(self):
        for flag in (False,None,1,'yes'):
            with self.assertRaises(UserError):
                workflow.Workflow().confirm(4,'bill',30,'revision',flag)

    def test_refuses_posted_foreign_or_non_mobile_invoice(self):
        currency=object()
        company=SimpleNamespace(id=4,currency_id=currency)
        for state,ref in [('posted','MOB-4-2-'+'a'*32),('draft','MOB-5-2-'+'a'*32),('draft','external')]:
            record=SimpleNamespace(company_id=company,currency_id=currency,state=state,ref=ref)
            with self.assertRaises(AccessError):
                workflow.mobile_sale_draft(record)

    def test_quantity_discount_update_preserves_existing_line_and_checks_stock(self):
        unit=mock.Mock(id=2)
        unit._compute_price.return_value=50
        unit._compute_quantity.side_effect=lambda q,*a,**kw:q
        product=SimpleNamespace(id=8,uom_id=unit,lst_price=50,_fields={'free_qty':True},is_storable=True,free_qty=10)
        line=SimpleNamespace(id=11,product_id=product,product_uom_id=unit)
        env=SimpleNamespace(company=SimpleNamespace(id=4))
        model=mock.Mock()
        model.search.return_value=product
        sale.products.return_value=model
        row=dict(line_id=11,product_id=8,unit_id=2,quantity=2,price=50,discount=100)
        result=workflow.validated_sale_commands(env,[line],[row])
        self.assertEqual(result,[('update',11,{'quantity':2,'price_unit':50,'discount':100})])
        with self.assertRaises(UserError):
            workflow.validated_sale_commands(env,[line],[row,row])
        with self.assertRaises(UserError):
            workflow.validated_sale_commands(env,[line],[row,dict(product_id=8,unit_id=2,quantity=9,price=50,discount=0)])
        with self.assertRaises(UserError):
            workflow.validated_sale_commands(env,[line],[dict(row,price=51)])

    def test_conflict_does_not_trigger_native_confirmation(self):
        record=mock.Mock()
        record.company_id.id=4
        model=mock.Mock()
        model.search.return_value=record
        instance=workflow.Workflow()
        with mock.patch.object(workflow,'company_env',return_value=object()), \
             mock.patch.object(workflow,'document_model',return_value=(model,[])), \
             mock.patch.object(instance,'preview',return_value={'revision':'new'}):
            with self.assertRaises(UserError):
                instance.confirm(4,'purchase',30,'old',True)
        record.button_confirm.assert_not_called()
        record.action_post.assert_not_called()
