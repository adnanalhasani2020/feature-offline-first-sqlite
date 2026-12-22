from odoo import Command, http
from odoo.exceptions import AccessError, UserError
from odoo.http import request

from .mobile_sale import scope


def task_domain(company, uid, team):
    domain = [('company_id', '=', company), ('project_id.company_id', '=', company),
              ('project_id.active', '=', True), ('is_closed', '=', False)]
    if not team:
        domain.append(('user_ids', 'in', [uid]))
    return domain


def assignment_values(title, employee, project, company):
    if (not isinstance(title, str) or not 1 <= len(title.strip()) <= 160
            or any(type(key) is not int or key <= 0 for key in (employee, project, company))):
        raise UserError('اختر موظفًا ومشروعًا واكتب عنوان المهمة')
    return dict(name=title.strip(), project_id=project, company_id=company)


def can_finish(record, uid):
    return bool(record and record.user_ids.ids == [uid]
                and not record.is_closed and record.state != '04_waiting_normal'
                and record.has_access('write'))


class Work(http.Controller):
    @http.route('/matjari_router/v1/work', type='jsonrpc', auth='user', methods=['POST'])
    def work(self, company, action='list', team=False, employee=None, project=None,
             title=None, task=None, before=None):
        if type(company) is not int or type(team) is not bool:
            raise AccessError('جهة عمل غير صالحة')
        env = scope(company)
        if 'project.task' not in env:
            return {'unavailable': 'إضافة المشاريع غير مثبّتة على الخادم'}
        tasks = env['project.task']
        manager = env.user.has_group('base.group_system') or env.user.has_group('project.group_project_manager')
        if (team or action == 'assign') and not manager:
            raise AccessError('إدارة مهام الفريق غير متاحة')
        if not tasks.has_access('read'):
            raise AccessError('لا تملك صلاحية قراءة المهام')
        projects = env['project.project']
        companies = [('company_id', '=', company), ('active', '=', True)]
        domain = task_domain(company, env.uid, team)
        if action == 'assign':
            vals = assignment_values(title, employee, project, company)
            if 'hr.employee' not in env or not team:
                raise AccessError('يلزم اختيار موظف من فريق المتجر')
            person = env['hr.employee'].search(companies + [('id', '=', employee)], limit=1)
            target = projects.search(companies + [('id', '=', project)], limit=1)
            user = person.user_id
            if not target or not user or user.share or not user.active or company not in user.company_ids.ids:
                raise AccessError('تحقق من مشروع المتجر وحساب الموظف')
            created = tasks.create(dict(vals, user_ids=[Command.set([user.id])]))
            if created.company_id.id != company or not created.with_user(user).has_access('read'):
                raise UserError('الموظف لا يملك صلاحية قراءة المهمة في هذا المشروع')
        elif action == 'finish':
            if team or type(task) is not int:
                raise AccessError('يمكن إتمام مهامك الشخصية فقط')
            record = tasks.search(domain + [('id', '=', task)], limit=1)
            if not can_finish(record, env.uid):
                raise UserError('راجع حالة المهمة والمكلّفين بها في أودو')
            record.write({'state': '1_done'})
        elif action != 'list':
            raise UserError('إجراء غير معروف')
        if before is not None:
            if type(before) is not int or before <= 0:
                raise UserError('صفحة غير صالحة')
            domain.append(('id', '<', before))
        records = tasks.search(domain, order='id desc', limit=41)
        result = dict(manager=manager, more=len(records) > 40, rows=[
            dict(id=r.id, title=r.name, project=r.project_id.name,
                 people='، '.join(r.user_ids.mapped('name')),
                 finish=not team and can_finish(r, env.uid))
            for r in records[:40]])
        if team:
            if 'hr.employee' not in env:
                result['notice'] = 'يلزم تثبيت الموارد البشرية لاختيار موظف'
            elif tasks.has_access('create') and env['hr.employee'].has_access('read'):
                result['employees'] = env['hr.employee'].search_read(
                    companies + [('user_id', '!=', False), ('user_id.share', '=', False),
                                 ('user_id.active', '=', True), ('user_id.company_ids', 'in', [company])],
                    ['name'], order='name, id')
                result['projects'] = projects.search_read(companies, ['name'], order='name, id')
            else:
                result['notice'] = 'يلزم إذن قراءة الموظفين وإنشاء المهام'
        return result
