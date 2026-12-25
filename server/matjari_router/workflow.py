"""Sales draft editing and explicit native purchase/bill workflow actions."""
import re

from odoo import http, Command
from odoo.exceptions import AccessError, UserError
from .operations import company_env, reader, resource_id, document_model
from .edit_data import digest, numeric, lock_record, assert_write
from .mobile_sale import products

PREFIX='/matjari_router/v1/workflow/'
SALE_REF=re.compile(r'^MOB-[0-9]+-[0-9]+-[a-f0-9]{32}$')
PAYMENT_REVIEW='تم تعديل المسودة؛ راجع اقتراح الدفع السابق. لم يسجل قبض.'


def sale_record(env, invoice):
    m=reader(env,'account.move').search([
        ('id','=',resource_id(invoice)),('company_id','=',env.company.id),
        ('move_type','=','out_invoice')],limit=1)
    if not m:
        raise AccessError('فاتورة البيع غير متاحة')
    return m


def mobile_sale_draft(move):
    if (move.state!='draft' or not move.ref or not SALE_REF.fullmatch(move.ref)
        or not move.ref.startswith(f'MOB-{move.company_id.id}-')
        or move.currency_id!=move.company_id.currency_id):
        raise AccessError('يمكن تحرير مسودات بيع متجري فقط')
    assert_write(move)
    lines=move.invoice_line_ids
    if not 1<=len(lines)<=100:
        raise UserError('عدد البنود غير مدعوم')
    for line in lines:
        if (line.display_type!='product' or not line.product_id or not line.product_uom_id
            or any(field in line._fields and line[field] for field in ('sale_line_ids','purchase_line_id','is_downpayment'))):
            raise AccessError('توجد بنود مرتبطة أو خاصة لا يدعمها المحرر')
    return lines


def sale_data(move):
    lines=mobile_sale_draft(move)
    values=dict(customer=move.partner_id.display_name,currency=move.currency_id.name,
        total=move.amount_total,untaxed=move.amount_untaxed,tax=move.amount_tax,
        lines=[dict(line_id=l.id,product_id=l.product_id.id,unit_id=l.product_uom_id.id,
                    name=l.product_id.display_name,unit=l.product_uom_id.name,
                    quantity=l.quantity,price=l.price_unit,discount=l.discount,
                    taxes=l.tax_ids.ids) for l in lines])
    return dict(company_id=move.company_id.id,id=move.id,values=values,
                revision=digest(dict(values,narration=move.narration or '',partner=move.partner_id.id)))


def validated_sale_commands(env,old_lines,rows):
    if not isinstance(rows,list) or not 1<=len(rows)<=100:
        raise UserError('أضف من بند إلى 100 بند')
    old={line.id:line for line in old_lines}
    used=set()
    counts={}
    commands=[]
    for row in rows:
        if not isinstance(row,dict) or set(row) not in (
            {'product_id','unit_id','quantity','price','discount'},
            {'product_id','unit_id','quantity','price','discount','line_id'}):
            raise UserError('بند غير صالح')
        product=products(env).search([('id','=',resource_id(row['product_id'])),
            ('sale_ok','=',True),('company_id','in',(False,env.company.id))],limit=1)
        if not product:
            raise AccessError('الصنف غير متاح')
        unit_id=resource_id(row['unit_id'])
        unit=product.uom_id
        if unit.id!=unit_id:
            unit=product.uom_ids.filtered(lambda u:u.id==unit_id) if 'uom_ids' in product._fields else False
        if not unit:
            raise UserError('وحدة البيع غير متاحة')
        quantity=numeric(row['quantity'],positive=True)
        price=numeric(row['price'])
        discount=numeric(row['discount'])
        if discount>100:
            raise UserError('الخصم يجب أن يكون بين صفر و100 بالمئة')
        current=product.uom_id._compute_price(product.lst_price,unit)
        if price!=current:
            raise UserError('تغير سعر الصنف؛ احذف البند وأضفه بالسعر الحالي')
        counts[product.id]=counts.get(product.id,0)+unit._compute_quantity(quantity,product.uom_id,round=False)
        if 'free_qty' in product._fields and product.is_storable and counts[product.id]>product.free_qty:
            raise UserError('الكمية الإجمالية تتجاوز المتاح')
        if 'line_id' in row:
            line_id=resource_id(row['line_id'])
            if line_id in used or line_id not in old or old[line_id].product_id!=product or old[line_id].product_uom_id!=unit:
                raise UserError('البند لا يتبع الفاتورة أو تغيرت وحدته')
            used.add(line_id)
            commands.append(Command.update(line_id,dict(quantity=quantity,price_unit=price,discount=discount)))
        else:
            commands.append(Command.create(dict(product_id=product.id,product_uom_id=unit.id,
                quantity=quantity,price_unit=price,discount=discount)))
    commands.extend(Command.delete(line_id) for line_id in old if line_id not in used)
    return commands


class Workflow(http.Controller):
    @http.route(PREFIX+'sale',type='jsonrpc',auth='user',methods=['POST'])
    def sale(self,company,invoice):
        return sale_data(sale_record(company_env(company),invoice))

    @http.route(PREFIX+'sale/options',type='jsonrpc',auth='user',methods=['POST'])
    def sale_options(self,company,query='',before_id=None):
        from .operations import query_args
        env=company_env(company)
        query=query_args(query,before_id)
        domain=[('company_id','in',(False,company)),('sale_ok','=',True)]
        if query:
            domain+=['|',('display_name','ilike',query),('barcode','=',query)]
        if before_id:
            domain.append(('id','<',before_id))
        rows=products(env).search(domain,order='id desc',limit=26)
        page=rows[:25]
        result=[]
        for p in page:
            units=p.uom_id
            if 'uom_ids' in p._fields:
                units|=p.uom_ids
            result.append(dict(id=p.id,name=p.display_name,
                stock=p.free_qty if 'free_qty' in p._fields and p.is_storable else None,
                units=[dict(id=u.id,name=u.name,price=p.uom_id._compute_price(p.lst_price,u),
                    factor=u._compute_quantity(1,p.uom_id,round=False)) for u in units]))
        return dict(company_id=company,currency=env.company.currency_id.name,rows=result,
                    next_before_id=page[-1].id if len(rows)>25 else None)

    @http.route(PREFIX+'sale/save',type='jsonrpc',auth='user',methods=['POST'])
    def sale_save(self,company,invoice,revision,rows):
        env=company_env(company)
        move=sale_record(env,invoice)
        lock_record(move,'account_move')
        if move.company_id.id!=company or revision!=sale_data(move)['revision']:
            raise UserError('تغيرت الفاتورة؛ أعد تحميل المسودة')
        old=mobile_sale_draft(move)
        commands=validated_sale_commands(env,old,rows)
        narration=move.narration or ''
        if PAYMENT_REVIEW not in narration:
            narration=narration+'<p>'+PAYMENT_REVIEW+'</p>'
        # No posting/payment or linked order modification. Odoo recomputes taxes.
        move.write(dict(invoice_line_ids=commands,narration=narration))
        return sale_data(move)

    @http.route(PREFIX+'purchase/preview',type='jsonrpc',auth='user',methods=['POST'])
    def preview(self,company,kind,document_id):
        env=company_env(company)
        model,domain=document_model(env,kind)
        record=model.search(domain+[('id','=',resource_id(document_id))],limit=1)
        if not record:
            raise AccessError('المستند غير متاح')
        assert_write(record)
        purchase=kind=='purchase'
        marker=record.origin if purchase else record.invoice_origin
        prefix='MOB-PUR-' if purchase else 'MOB-BILL-'
        if (record.state!='draft' or not marker or not marker.startswith(prefix+str(company)+'-')
            or record.currency_id!=record.company_id.currency_id
            or (not purchase and record.move_type!='in_invoice')):
            raise AccessError('الاعتماد متاح لمسودات متجري اليدوية فقط')
        lines=record.order_line if purchase else record.invoice_line_ids
        if not 1<=len(lines)<=50:
            raise UserError('عدد البنود غير مدعوم')
        snapshot=[]
        for line in lines:
            if not line.product_id or line.display_type not in (False,'product') or any(
                field in line._fields and line[field] for field in ('purchase_line_id','invoice_lines','move_ids','sale_line_ids')):
                raise AccessError('المستند يتضمن بنوداً خاصة أو روابط تحتاج مراجعة أودو')
            unit_field='product_uom_id' if 'product_uom_id' in line._fields else 'product_uom'
            tax_field='tax_ids' if 'tax_ids' in line._fields else 'taxes_id'
            snapshot.append(dict(id=line.id,product=line.product_id.id,name=line.name,
                unit=line[unit_field].id,qty=line.product_qty if purchase else line.quantity,
                price=line.price_unit,discount=line.discount if 'discount' in line._fields else 0,
                taxes=line[tax_field].ids if tax_field in line._fields else [],
                planned=str(line.date_planned) if purchase else None,
                account=line.account_id.id if 'account_id' in line._fields else None))
        return dict(company_id=company,id=record.id,kind=kind,revision=digest(dict(
            lines=snapshot,partner=record.partner_id.id,currency=record.currency_id.id,
            reference=record.partner_ref if purchase else record.ref,
            date=str(record.date_order if purchase else record.invoice_date),
            total=record.amount_total,untaxed=record.amount_untaxed,tax=record.amount_tax,state=record.state)),
            number=record.name or '/',supplier=record.partner_id.display_name,
            currency=record.currency_id.name,total=record.amount_total,tax=record.amount_tax,
            state=record.state)

    @http.route(PREFIX+'purchase/confirm',type='jsonrpc',auth='user',methods=['POST'])
    def confirm(self,company,kind,document_id,revision,confirmed=False):
        if confirmed is not True:
            raise UserError('يتطلب الإجراء تأكيداً صريحاً')
        env=company_env(company)
        model,domain=document_model(env,kind)
        record=model.search(domain+[('id','=',resource_id(document_id))],limit=1)
        if not record:
            raise AccessError('المستند غير متاح')
        lock_record(record,'purchase_order' if kind=='purchase' else 'account_move')
        if record.company_id.id!=company:
            raise AccessError('تغيرت جهة المستند')
        current=self.preview(company,kind,document_id)
        if revision!=current['revision']:
            raise UserError('تغير المستند؛ راجع الإجمالي من جديد')
        if kind=='purchase':
            record.button_confirm()
            if record.state not in ('purchase','to approve','done'):
                raise UserError('لم يتأكد أمر الشراء. راجع أودو.')
        else:
            # Posting creates accounting entries, not a payment.
            record.action_post()
            if record.state!='posted':
                raise UserError('لم يتم ترحيل الفاتورة. راجع المتطلبات في أودو.')
        return dict(company_id=company,id=record.id,kind=kind,state=record.state)
