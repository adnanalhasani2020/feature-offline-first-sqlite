"""Read-only operational screens backed by native Odoo records."""
from datetime import date
from odoo import http
from odoo.exceptions import AccessError, UserError
from .mobile_sale import scope

PREFIX = '/matjari_router/v1/operations/'
EXPENSE = ('expense', 'expense_depreciation', 'expense_direct_cost')
INCOME = ('income', 'income_other')


def company_env(company):
    if type(company) is not int or company <= 0:
        raise AccessError('حدد جهة العمل')
    return scope(company)


def available(env, model):
    return model in env.registry.models and env[model].has_access('read')


def reader(env, model):
    if not available(env, model):
        raise AccessError('الإضافة أو صلاحية القراءة غير متاحة')
    return env[model]


def query_args(query, cursor):
    if not isinstance(query, str) or len(query) > 100:
        raise UserError('البحث غير صالح')
    if cursor is not None and (type(cursor) is not int or cursor <= 0):
        raise UserError('الصفحة غير صالحة')
    return query.strip()


def period(start, end):
    try:
        if not isinstance(start, str) or not isinstance(end, str):
            raise ValueError()
        a, b = date.fromisoformat(start), date.fromisoformat(end)
        if a.isoformat() != start or b.isoformat() != end or not 0 <= (b-a).days <= 366:
            raise ValueError()
        return a, b
    except ValueError:
        raise UserError('حدد فترة صحيحة لا تتجاوز 367 يوماً')


def resource_id(value):
    if type(value) is not int or value <= 0:
        raise UserError('المعرّف غير صالح')
    return value


def document_model(env, kind):
    if kind == 'purchase':
        return reader(env, 'purchase.order'), [('company_id', '=', env.company.id)]
    if kind == 'bill':
        return reader(env, 'account.move'), [
            ('company_id', '=', env.company.id), ('move_type', 'in', ('in_invoice', 'in_refund'))]
    raise UserError('نوع المستند غير متاح')


def document_row(record, kind):
    purchase = kind == 'purchase'
    data = dict(id=record.id, number=record.name or '/', supplier=record.partner_id.display_name,
                date=str(record.date_order.date() if purchase else record.invoice_date or record.date),
                state=record.state, currency=record.currency_id.name,
                total=record.amount_total, untaxed=record.amount_untaxed, tax=record.amount_tax)
    marker=record.origin if purchase else record.invoice_origin
    prefix='MOB-PUR-' if purchase else 'MOB-BILL-'
    data['editable']=bool(record.state=='draft' and marker and marker.startswith(prefix+str(record.company_id.id)+'-') and record.has_access('write') and record.currency_id==record.company_id.currency_id)
    if purchase:
        data['billing_state'] = record.invoice_status
    else:
        data.update(payment_state=record.payment_state, remaining=record.amount_residual,
                    move_type=record.move_type)
    return data


def cash_journal_domain(company):
    return [('company_id', '=', company), ('type', 'in', ('cash', 'bank')),
            ('default_account_id.account_type', '=', 'asset_cash')]


class Operations(http.Controller):
    @http.route(PREFIX+'capabilities', type='jsonrpc', auth='user', methods=['POST'])
    def capabilities(self, company):
        env = company_env(company)
        purchase = available(env, 'purchase.order') and available(env, 'purchase.order.line')
        bills = available(env, 'account.move') and available(env, 'account.move.line')
        partners = available(env, 'res.partner') and 'supplier_rank' in env['res.partner']._fields
        ledger = available(env, 'account.move.line') and available(env, 'account.account')
        cash = ledger and available(env, 'account.journal')
        return dict(company_id=company, purchase=purchase, bills=bills, suppliers=partners,
                    ledger=ledger, cash=cash, sales=bills)

    @http.route(PREFIX+'suppliers', type='jsonrpc', auth='user', methods=['POST'])
    def suppliers(self, company, query='', before_id=None):
        env = company_env(company)
        query = query_args(query, before_id)
        model = reader(env, 'res.partner')
        if 'supplier_rank' not in model._fields:
            raise AccessError('إضافة الموردين غير متاحة')
        domain = [('supplier_rank', '>', 0), ('company_id', 'in', (False, company))]
        if before_id:
            domain.append(('id', '<', before_id))
        if query:
            domain += ['|', ('name', 'ilike', query), ('ref', 'ilike', query)]
        rows = model.search(domain, order='id desc', limit=26)
        page = rows[:25]
        return dict(company_id=company, rows=[
            dict(id=r.id, name=r.display_name, city=r.city or '', phone=r.phone or '',
                 shared=not bool(r.company_id)) for r in page],
            next_before_id=page[-1].id if len(rows)>25 else None)

    @http.route(PREFIX+'documents', type='jsonrpc', auth='user', methods=['POST'])
    def documents(self, company, kind, query='', before_id=None, state='all', supplier=None):
        env = company_env(company)
        query = query_args(query, before_id)
        model, domain = document_model(env, kind)
        states = ('all', 'draft', 'sent', 'to approve', 'purchase', 'done', 'cancel') if kind == 'purchase' else ('all', 'draft', 'posted', 'cancel')
        if state not in states:
            raise UserError('الحالة غير صالحة')
        if state != 'all':
            domain.append(('state', '=', state))
        if supplier is not None:
            domain.append(('partner_id', '=', resource_id(supplier)))
        if before_id:
            domain.append(('id', '<', before_id))
        if query:
            domain += ['|', ('name', 'ilike', query), ('partner_id.name', 'ilike', query)]
        rows = model.search(domain, order='id desc', limit=26)
        page = rows[:25]
        return dict(company_id=company, kind=kind, rows=[document_row(r, kind) for r in page],
                    next_before_id=page[-1].id if len(rows)>25 else None)

    @http.route(PREFIX+'detail', type='jsonrpc', auth='user', methods=['POST'])
    def detail(self, company, kind, document_id, after_id=0):
        env = company_env(company)
        resource_id(document_id)
        if type(after_id) is not int or after_id < 0:
            raise UserError('الصفحة غير صالحة')
        model, domain = document_model(env, kind)
        document = model.search(domain + [('id', '=', document_id)], limit=1)
        if not document:
            raise AccessError('المستند غير متاح')
        purchase = kind == 'purchase'
        line_model = reader(env, 'purchase.order.line' if purchase else 'account.move.line')
        line_domain = [('order_id' if purchase else 'move_id', '=', document.id),
                       ('company_id', '=', company), ('id', '>', after_id),
                       ('display_type', 'in', (False, 'product') if purchase else ('product',))]
        rows = line_model.search(line_domain, order='id', limit=51)
        page = rows[:50]
        result = []
        for line in page:
            # Odoo purchase units changed names across supported core versions.
            unit_field = 'product_uom_id' if 'product_uom_id' in line._fields else 'product_uom'
            result.append(dict(id=line.id, name=line.name or '',
                quantity=line.product_qty if purchase else line.quantity,
                unit=line[unit_field].name or '', price=line.price_unit,
                subtotal=line.price_subtotal, total=line.price_total))
        return dict(company_id=company, kind=kind, document=document_row(document, kind), rows=result,
                    next_after_id=page[-1].id if len(rows)>50 else None)

    @http.route(PREFIX+'journals', type='jsonrpc', auth='user', methods=['POST'])
    def journals(self, company, before_id=None):
        env = company_env(company)
        query_args('', before_id)
        domain = cash_journal_domain(company)
        if before_id:
            domain.append(('id', '<', before_id))
        rows = reader(env, 'account.journal').search(domain, order='id desc', limit=26)
        page = rows[:25]
        return dict(company_id=company, rows=[dict(id=r.id, name=r.name, type=r.type) for r in page],
                    next_before_id=page[-1].id if len(rows)>25 else None)

    @http.route(PREFIX+'ledger', type='jsonrpc', auth='user', methods=['POST'])
    def ledger(self, company, kind, start, end, query='', before_id=None, journal=None):
        env = company_env(company)
        a,b = period(start,end)
        query = query_args(query,before_id)
        model = reader(env,'account.move.line')
        domain = [('company_id','=',company),('parent_state','=','posted'),('date','>=',a),('date','<=',b)]
        if kind in ('income','expense'):
            domain.append(('account_id.account_type','in',INCOME if kind=='income' else EXPENSE))
        elif kind == 'cash':
            entry = reader(env,'account.journal').search(cash_journal_domain(company)+[('id','=',resource_id(journal))],limit=1)
            if not entry:
                raise AccessError('دفتر الصندوق أو البنك غير متاح')
            domain += [('journal_id','=',entry.id),('account_id','=',entry.default_account_id.id)]
        else:
            raise UserError('نوع الحركة غير صالح')
        if query:
            domain += ['|',('name','ilike',query),('partner_id.name','ilike',query)]
        # Aggregate all matching posted entries before applying the page cursor.
        totals = model._read_group(list(domain), [], ['debit:sum','credit:sum','__count'])
        debit,credit,count = totals[0] if totals else (0,0,0)
        if before_id:
            domain.append(('id','<',before_id))
        rows = model.search(domain,order='id desc',limit=26)
        page = rows[:25]
        return dict(company_id=company, kind=kind, start=start, end=end,
            currency=env.company.currency_id.name, debit=debit or 0, credit=credit or 0, count=count or 0,
            rows=[dict(id=r.id,name=r.name or r.move_id.name or '',date=str(r.date),
                reference=r.move_id.name or '',partner=r.partner_id.display_name or '',
                account=r.account_id.display_name, debit=r.debit,credit=r.credit) for r in page],
            next_before_id=page[-1].id if len(rows)>25 else None)

    @http.route(PREFIX+'sales_report', type='jsonrpc', auth='user', methods=['POST'])
    def sales_report(self, company, start, end):
        env = company_env(company)
        a,b = period(start,end)
        model = reader(env,'account.move')
        domain = [('company_id','=',company),('state','=','posted'),
            ('move_type','in',('out_invoice','out_refund')),('invoice_date','>=',a),('invoice_date','<=',b)]
        groups = model._read_group(domain,['currency_id','move_type'],['amount_total:sum','amount_untaxed:sum','__count'])
        result = {}
        for currency,kind,total,untaxed,count in groups:
            row = result.setdefault(currency.id,dict(currency=currency.name,sales=0,refunds=0,
                sales_untaxed=0,refunds_untaxed=0,invoices=0,refund_count=0))
            if kind == 'out_invoice':
                row.update(sales=total or 0,sales_untaxed=untaxed or 0,invoices=count)
            else:
                row.update(refunds=total or 0,refunds_untaxed=untaxed or 0,refund_count=count)
        return dict(company_id=company,start=start,end=end,rows=list(result.values()))
