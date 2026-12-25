"""Native, explicitly confirmed direct cash entries. Trade-account payments stay in vouchers."""
from odoo import http, Command
from odoo.exceptions import AccessError, UserError
from .operations import company_env, reader, resource_id, query_args, cash_journal_domain, INCOME, EXPENSE
from .edit_data import digest, numeric, check_date, make_marker, lock_record, assert_write

PREFIX='/matjari_router/v1/cash/'
MARKER='MOB-CASH-'


def journal_record(env,journal_id,physical=False):
    domain=cash_journal_domain(env.company.id)+[('id','=',resource_id(journal_id))]
    if physical:
        domain.append(('type','=','cash'))
    journal=reader(env,'account.journal').search(domain,limit=1)
    if not journal or (journal.currency_id and journal.currency_id!=env.company.currency_id):
        raise AccessError('الدفتر غير متاح أو عملته مختلفة عن عملة الشركة')
    if journal.default_account_id.currency_id and journal.default_account_id.currency_id!=env.company.currency_id:
        raise AccessError('عملة حساب السيولة مختلفة')
    return journal


def counterpart_domain(env,kind):
    if kind not in ('income','expense'):
        raise UserError('نوع الحركة غير صالح')
    return [('company_ids','in',[env.company.id]),('active','=',True),
            ('account_type','in',INCOME if kind=='income' else EXPENSE),
            ('tax_ids','=',False),'|',('currency_id','=',False),('currency_id','=',env.company.currency_id.id)]


def counterpart(env,kind,account_id):
    account=reader(env,'account.account').search(counterpart_domain(env,kind)+[('id','=',resource_id(account_id))],limit=1)
    if not account:
        raise AccessError('الحساب غير متاح أو يتطلب معالجة ضريبية')
    return account


def description(value):
    if not isinstance(value,str) or not value.strip() or len(value)>200:
        raise UserError('أدخل وصف الحركة')
    return value.strip()


def row(move):
    journal=move.journal_id
    lines=move.line_ids
    cash=lines.filtered(lambda l:l.account_id==journal.default_account_id)
    other=lines-cash
    if (move.currency_id!=move.company_id.currency_id or len(lines)!=2 or len(cash)!=1 or len(other)!=1 or cash.balance==0
        or move.company_id.currency_id.compare_amounts(cash.balance+other.balance,0)!=0
        or any(line.partner_id or line.tax_ids or line.tax_line_id or (line.currency_id and line.currency_id!=move.company_id.currency_id) for line in lines)):
        raise AccessError('الحركة ليست مسودة قبض أو صرف مباشر مدعومة')
    kind='income' if cash.balance>0 else 'expense'
    if other.account_id.account_type not in (INCOME if kind=='income' else EXPENSE):
        raise AccessError('الحساب المقابل غير مدعوم')
    data=dict(id=move.id,number=move.name or '/',state=move.state,date=str(move.date),
        journal_id=journal.id,journal=journal.name,kind=kind,account_id=other.account_id.id,
        account=other.account_id.display_name,amount=abs(cash.balance),currency=move.company_id.currency_id.name,
        description=other.name or cash.name or '',cash_line=cash.id,other_line=other.id)
    return dict(data,revision=digest(dict(data,cash_account=cash.account_id.id,
        cash_debit=cash.debit,cash_credit=cash.credit,other_debit=other.debit,other_credit=other.credit)))


def entry(env,move_id):
    move=reader(env,'account.move').search([('id','=',resource_id(move_id)),('company_id','=',env.company.id),
        ('move_type','=','entry'),('ref','=like',MARKER+str(env.company.id)+'-%')],limit=1)
    if not move:
        raise AccessError('الحركة غير متاحة')
    return move


def new_values(env,journal,account,kind,amount,label):
    amount=env.company.currency_id.round(numeric(amount,positive=True))
    if amount<=0 or journal.default_account_id==account:
        raise UserError('المبلغ أو الحساب غير صالح')
    debit,credit=(amount,0) if kind=='income' else (0,amount)
    return (dict(name=label,account_id=journal.default_account_id.id,debit=debit,credit=credit),
            dict(name=label,account_id=account.id,debit=credit,credit=debit))


class CashFlow(http.Controller):
    @http.route(PREFIX+'accounts',type='jsonrpc',auth='user',methods=['POST'])
    def accounts(self,company,kind,query='',before_id=None):
        env=company_env(company)
        query=query_args(query,before_id)
        domain=counterpart_domain(env,kind)
        if before_id:
            domain.append(('id','<',before_id))
        if query:
            domain += ['|',('name','ilike',query),('code','ilike',query)]
        rows=reader(env,'account.account').search(domain,order='id desc',limit=26)
        page=rows[:25]
        return dict(company_id=company,kind=kind,rows=[dict(id=a.id,name=a.display_name) for a in page],
            next_before_id=page[-1].id if len(rows)>25 else None)

    @http.route(PREFIX+'entries',type='jsonrpc',auth='user',methods=['POST'])
    def entries(self,company,journal_id,query='',before_id=None):
        env=company_env(company)
        journal=journal_record(env,journal_id)
        query=query_args(query,before_id)
        domain=[('company_id','=',company),('journal_id','=',journal.id),('move_type','=','entry'),
            ('ref','=like',MARKER+str(company)+'-%')]
        if before_id:
            domain.append(('id','<',before_id))
        if query:
            domain+=['|',('name','ilike',query),('line_ids.name','ilike',query)]
        moves=reader(env,'account.move').search(domain,order='id desc',limit=26)
        page=moves[:25]
        data=[]
        for move in page:
            # A natively changed entry is still visible, but not editable via the simplified screen.
            try:
                data.append(row(move))
            except AccessError:
                data.append(dict(id=move.id,number=move.name or '/',state=move.state,date=str(move.date),
                    journal=journal.name,unsupported=True))
        return dict(company_id=company,journal_id=journal.id,currency=env.company.currency_id.name,
            rows=data,next_before_id=page[-1].id if len(moves)>25 else None)

    @http.route(PREFIX+'entry',type='jsonrpc',auth='user',methods=['POST'])
    def detail(self,company,move_id):
        env=company_env(company)
        move=entry(env,move_id)
        journal_record(env,move.journal_id.id)
        return dict(company_id=company,**row(move))

    @http.route(PREFIX+'save',type='jsonrpc',auth='user',methods=['POST'])
    def save(self,company,journal_id,kind,account_id,amount,label,day,token,move_id=None,revision=None):
        env=company_env(company)
        journal=journal_record(env,journal_id)
        account=counterpart(env,kind,account_id)
        label=description(label)
        day=check_date(day)
        cash,other=new_values(env,journal,account,kind,amount,label)
        moves=reader(env,'account.move')
        if move_id is None:
            marker=make_marker(env,MARKER,token)
            move=moves.search([('company_id','=',company),('move_type','=','entry'),('ref','=',marker)],limit=1)
            if not move:
                move=moves.create(dict(move_type='entry',company_id=company,journal_id=journal.id,
                    currency_id=env.company.currency_id.id,date=day,ref=marker,
                    line_ids=[Command.create(cash),Command.create(other)]))
        else:
            move=entry(env,move_id)
            lock_record(move,'account_move')
            old=row(move)
            if move.state!='draft' or move.company_id.id!=company or old['revision']!=revision:
                raise UserError('تغيرت الحركة أو لم تعد مسودة')
            if old['journal_id']!=journal.id or old['kind']!=kind:
                raise UserError('لا يمكن تغيير الدفتر أو اتجاه المسودة')
            move.write(dict(date=day,line_ids=[Command.update(old['cash_line'],cash),Command.update(old['other_line'],other)]))
        return dict(company_id=company,**row(move))

    @http.route(PREFIX+'post',type='jsonrpc',auth='user',methods=['POST'])
    def post(self,company,move_id,revision,confirmed=False):
        if confirmed is not True:
            raise UserError('يتطلب الترحيل تأكيداً صريحاً')
        env=company_env(company)
        move=entry(env,move_id)
        lock_record(move,'account_move')
        old=row(move)
        if move.state!='draft' or move.company_id.id!=company or revision!=old['revision']:
            raise UserError('تغيرت الحركة؛ راجعها من جديد')
        journal_record(env,old['journal_id'])
        counterpart(env,old['kind'],old['account_id'])
        move.action_post()
        if move.state!='posted':
            raise UserError('لم يتم ترحيل القيد')
        return dict(company_id=company,**row(move))
