-- V27: project, service delivery and timesheet projections.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v27_guard (previous_version INTEGER CHECK(previous_version=26));
INSERT OR ROLLBACK INTO matjari_v27_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v27_guard;
CREATE TABLE project_project_stage (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)), sequence INTEGER, fold INTEGER CHECK(fold IN(0,1)),
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, rotting_threshold_days INTEGER, write_date TEXT
);
CREATE TABLE project_task_type (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)), sequence INTEGER, fold INTEGER CHECK(fold IN(0,1)),
 user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, rotting_threshold_days INTEGER, rating_active INTEGER CHECK(rating_active IN(0,1)), write_date TEXT
);
CREATE TABLE project_tags (id INTEGER PRIMARY KEY, name TEXT NOT NULL, color INTEGER, write_date TEXT);
CREATE TABLE project_task_recurrence (
 id INTEGER PRIMARY KEY, repeat_interval INTEGER, repeat_unit TEXT, repeat_type TEXT, repeat_until TEXT, write_date TEXT
);
CREATE TABLE project_project (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, description TEXT, active INTEGER CHECK(active IN(0,1)), sequence INTEGER,
 partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED,
 account_id INTEGER REFERENCES account_analytic_account(id) DEFERRABLE INITIALLY DEFERRED, user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, stage_id INTEGER REFERENCES project_project_stage(id) DEFERRABLE INITIALLY DEFERRED,
 privacy_visibility TEXT, label_tasks TEXT, color INTEGER, date_start TEXT, date TEXT,
 allow_task_dependencies INTEGER CHECK(allow_task_dependencies IN(0,1)), allow_milestones INTEGER CHECK(allow_milestones IN(0,1)),
 allow_recurring_tasks INTEGER CHECK(allow_recurring_tasks IN(0,1)), is_template INTEGER CHECK(is_template IN(0,1)),
 task_count INTEGER, open_task_count INTEGER, closed_task_count INTEGER, task_completion_percentage TEXT,
 date_last_stage_update TEXT, last_update_id INTEGER REFERENCES project_update(id) DEFERRABLE INITIALLY DEFERRED, last_update_status TEXT,
 milestone_count INTEGER, milestone_count_reached INTEGER,
 allow_billable INTEGER CHECK(allow_billable IN(0,1)), sale_line_id INTEGER REFERENCES sale_order_line(id) DEFERRABLE INITIALLY DEFERRED, sale_order_id INTEGER REFERENCES sale_order(id) DEFERRABLE INITIALLY DEFERRED,
 sale_order_amount_total TEXT, invoice_count INTEGER, real_cost TEXT,
 allow_timesheets INTEGER CHECK(allow_timesheets IN(0,1)), timesheet_encode_uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED,
 allocated_hours TEXT, effective_hours TEXT, remaining_hours TEXT, total_timesheet_time TEXT,
 resource_calendar_id INTEGER, write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE project_milestone (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, sequence INTEGER, project_id INTEGER NOT NULL REFERENCES project_project(id) DEFERRABLE INITIALLY DEFERRED,
 deadline TEXT, is_reached INTEGER CHECK(is_reached IN(0,1)), reached_date TEXT, task_count INTEGER, done_task_count INTEGER, write_date TEXT
);
CREATE TABLE project_update (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, status TEXT, progress INTEGER, user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED,
 description TEXT, date TEXT, project_id INTEGER NOT NULL REFERENCES project_project(id) DEFERRABLE INITIALLY DEFERRED, task_count INTEGER, closed_task_count INTEGER, write_date TEXT
);
CREATE TABLE project_task (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, description TEXT, active INTEGER CHECK(active IN(0,1)), priority TEXT, sequence INTEGER,
 stage_id INTEGER REFERENCES project_task_type(id) DEFERRABLE INITIALLY DEFERRED, state TEXT, is_closed INTEGER CHECK(is_closed IN(0,1)),
 create_date TEXT, date_end TEXT, date_assign TEXT, date_deadline TEXT, date_last_stage_update TEXT,
 project_id INTEGER REFERENCES project_project(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
 parent_id INTEGER REFERENCES project_task(id) DEFERRABLE INITIALLY DEFERRED, milestone_id INTEGER REFERENCES project_milestone(id) DEFERRABLE INITIALLY DEFERRED, recurrence_id INTEGER REFERENCES project_task_recurrence(id) DEFERRABLE INITIALLY DEFERRED,
 allocated_hours TEXT, subtask_allocated_hours TEXT, display_in_project INTEGER CHECK(display_in_project IN(0,1)), color INTEGER,
 recurring_task INTEGER CHECK(recurring_task IN(0,1)), is_template INTEGER CHECK(is_template IN(0,1)), subtask_count INTEGER, closed_subtask_count INTEGER,
 sale_order_id INTEGER REFERENCES sale_order(id) DEFERRABLE INITIALLY DEFERRED, sale_line_id INTEGER REFERENCES sale_order_line(id) DEFERRABLE INITIALLY DEFERRED, task_to_invoice INTEGER CHECK(task_to_invoice IN(0,1)),
 allow_billable INTEGER CHECK(allow_billable IN(0,1)), allow_timesheets INTEGER CHECK(allow_timesheets IN(0,1)), effective_hours TEXT, remaining_hours TEXT,
 total_hours_spent TEXT, subtask_effective_hours TEXT, progress TEXT, overtime TEXT, write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE project_project_project_tags_rel (left_id INTEGER NOT NULL REFERENCES project_project(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES project_tags(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE project_task_tags_rel (left_id INTEGER NOT NULL REFERENCES project_task(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES project_tags(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE project_task_type_rel (left_id INTEGER NOT NULL REFERENCES project_task_type(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES project_project(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE project_task_user_rel (left_id INTEGER NOT NULL REFERENCES project_task(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
CREATE TABLE task_dependencies_rel (left_id INTEGER NOT NULL REFERENCES project_task(id) DEFERRABLE INITIALLY DEFERRED, right_id INTEGER NOT NULL REFERENCES project_task(id) DEFERRABLE INITIALLY DEFERRED, PRIMARY KEY(left_id,right_id));
ALTER TABLE account_analytic_line ADD COLUMN project_id INTEGER REFERENCES project_project(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_analytic_line ADD COLUMN task_id INTEGER REFERENCES project_task(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_analytic_line ADD COLUMN parent_task_id INTEGER REFERENCES project_task(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_analytic_line ADD COLUMN employee_id INTEGER REFERENCES hr_employee(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_analytic_line ADD COLUMN department_id INTEGER REFERENCES hr_department(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_analytic_line ADD COLUMN manager_id INTEGER REFERENCES hr_employee(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_analytic_line ADD COLUMN encoding_uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_analytic_line ADD COLUMN readonly_timesheet INTEGER CHECK(readonly_timesheet IN(0,1));
ALTER TABLE account_analytic_line ADD COLUMN milestone_id INTEGER REFERENCES project_milestone(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_analytic_line ADD COLUMN sequence INTEGER;
ALTER TABLE account_analytic_line ADD COLUMN so_line INTEGER REFERENCES sale_order_line(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_analytic_line ADD COLUMN is_so_line_edited INTEGER CHECK(is_so_line_edited IN(0,1));
ALTER TABLE account_analytic_line ADD COLUMN allow_billable INTEGER CHECK(allow_billable IN(0,1));
ALTER TABLE sale_order_line ADD COLUMN project_id INTEGER REFERENCES project_project(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE sale_order_line ADD COLUMN task_id INTEGER REFERENCES project_task(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_template ADD COLUMN service_tracking TEXT;
ALTER TABLE product_template ADD COLUMN project_id INTEGER REFERENCES project_project(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_template ADD COLUMN project_template_id INTEGER REFERENCES project_project(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_template ADD COLUMN task_template_id INTEGER REFERENCES project_task(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE product_template ADD COLUMN service_policy TEXT;
ALTER TABLE product_template ADD COLUMN service_type TEXT;
CREATE INDEX project_company_stage_idx ON project_project(company_id,stage_id);
CREATE INDEX project_task_project_stage_idx ON project_task(project_id,stage_id);
CREATE INDEX project_task_parent_idx ON project_task(parent_id);
CREATE INDEX analytic_line_project_task_idx ON account_analytic_line(project_id,task_id,date);
DELETE FROM sync_cursor WHERE model IN ('project.project','project.project.stage','project.task','project.task.type','project.task.recurrence','project.tags','project.milestone','project.update','account.analytic.line','sale.order.line','product.template');
PRAGMA user_version = 27;
COMMIT;
