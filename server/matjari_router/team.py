import re
from datetime import timedelta

from odoo import fields, http, models
from odoo.exceptions import AccessError, UserError
from odoo.http import request


class TeamInvite(models.Model):
    _name = 'matjari.team.invite'
    _description = 'Matjari limited team assignment'
    _order = 'id desc'

    store_id = fields.Many2one('res.company', required=True, ondelete='restrict')
    member_id = fields.Many2one('res.users', required=True, ondelete='restrict')
    issuer_id = fields.Many2one('res.users', required=True, ondelete='restrict')
    task = fields.Char(required=True)
    can_finish = fields.Boolean()
    deadline = fields.Datetime(required=True)
    state = fields.Selection([(k, k) for k in (
        'pending', 'active', 'declined', 'revoked', 'done', 'left', 'expired'
    )], required=True, default='pending')
    decided_at = fields.Datetime()
    closed_at = fields.Datetime()
    closed_by = fields.Many2one('res.users')
    _unique_open = models.UniqueIndex(
        "(store_id, member_id) WHERE state IN ('pending', 'active') AND closed_at IS NULL",
        'يوجد تكليف مفتوح لهذا الشخص',
    )


def transition(state, action, manager, can_finish, expired):
    if expired:
        return None
    if manager:
        return 'revoked' if action == 'revoke' and state in ('pending', 'active') else None
    if state == 'pending':
        return {'accept': 'active', 'decline': 'declined'}.get(action)
    if state == 'active':
        if action == 'leave':
            return 'left'
        if action == 'finish' and can_finish:
            return 'done'
    return None


def check_manager(env, company):
    if (type(company) is not int or not env.user.has_group('base.group_system')
            or company not in env.user.company_ids.ids):
        raise AccessError('إدارة الفريق غير متاحة لهذا الحساب')


class Team(http.Controller):
    @http.route('/matjari_router/v1/team', type='jsonrpc', auth='user', methods=['POST'])
    def team(self, company=None, action='list', number='', task='', hours=24,
             can_finish=False, assignment=None):
        env = request.env
        manager = company is not None
        if manager:
            check_manager(env, company)
        domain = [('store_id', '=', company)] if manager else [('member_id', '=', env.uid)]
        # No model ACLs. Only this endpoint can access a scoped assignment.
        model = env['matjari.team.invite'].sudo().with_context({})
        now = fields.Datetime.now()
        if action == 'invite' and manager:
            if (not isinstance(number, str) or not re.fullmatch(r'\+[1-9][0-9]{7,14}', number)
                    or not isinstance(task, str) or not 1 <= len(task.strip()) <= 160
                    or type(hours) is not int or hours not in (1, 24, 168, 720)
                    or type(can_finish) is not bool):
                raise UserError('راجع الرقم الدولي والمهمة والمدة')
            identity = env['matjari.phone.identity'].sudo().search([('number', '=', number)], limit=1)
            member = identity.user_id
            if not member or not member.active or member.id == env.uid or member._is_public():
                raise UserError('تعذر إرسال الدعوة لهذا الرقم')
            if not member.share and company in member.company_ids.ids:
                raise UserError('هذا المستخدم ضمن فريق المتجر. استخدم مهام المشاريع')
            previous = model.search(domain + [('member_id', '=', member.id),
                ('state', 'in', ['pending', 'active']), ('closed_at', '=', False)])
            if any(r.deadline > now for r in previous):
                raise UserError('توجد دعوة أو مهمة سارية')
            for row in previous:
                row.write({'closed_at': row.deadline, 'state': 'expired'})
            model.create(dict(store_id=company, member_id=member.id, issuer_id=env.uid,
                              task=task.strip(), deadline=now + timedelta(hours=hours),
                              can_finish=can_finish, state='pending'))
        elif action != 'list':
            if type(assignment) is not int or not isinstance(action, str):
                raise AccessError('طلب غير صالح')
            row = model.search(domain + [('id', '=', assignment)], limit=1)
            if not row:
                raise AccessError('التكليف غير متاح')
            env.cr.execute('SELECT id FROM matjari_team_invite WHERE id = %s FOR UPDATE', [row.id])
            row.invalidate_recordset()
            now = fields.Datetime.now()
            target = transition(row.state, action, manager, row.can_finish, row.deadline <= now)
            if not target:
                raise UserError('انتهت الصلاحية أو تغيرت حالة التكليف')
            changes = {'state': target}
            if row.state == 'pending' and not manager:
                changes['decided_at'] = now
            if target != 'active':
                changes.update(closed_at=now, closed_by=env.uid)
            row.write(changes)
        rows = model.search(domain + [('deadline', '>', now), ('state', 'in', ['pending', 'active'])])
        history = model.search(domain + ['|', ('deadline', '<=', now),
                                         ('state', 'not in', ['pending', 'active'])], limit=30)
        return {'rows': [dict(id=r.id, name=r.member_id.name if manager else r.store_id.name,
                    task=r.task, can_finish=r.can_finish, deadline=fields.Datetime.to_string(r.deadline),
                    state='expired' if r.deadline <= now and r.state in ('pending','active') else r.state)
                    for r in list(rows) + list(history)]}
