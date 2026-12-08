-- V19: expense and minimal authorized employee snapshots.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;
CREATE TEMP TABLE matjari_v19_guard (previous_version INTEGER CHECK(previous_version=18));
INSERT OR ROLLBACK INTO matjari_v19_guard SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v19_guard;
CREATE TABLE hr_department (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, complete_name TEXT, active INTEGER CHECK(active IN(0,1)),
 company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, parent_id INTEGER REFERENCES hr_department(id) DEFERRABLE INITIALLY DEFERRED, manager_id INTEGER REFERENCES hr_employee(id) DEFERRABLE INITIALLY DEFERRED,
 parent_path TEXT, color INTEGER, write_date TEXT
);
CREATE TABLE hr_job (
 id INTEGER PRIMARY KEY, name TEXT NOT NULL, active INTEGER CHECK(active IN(0,1)), sequence INTEGER,
 department_id INTEGER REFERENCES hr_department(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED, write_date TEXT
);
CREATE TABLE hr_employee (
 id INTEGER PRIMARY KEY, name TEXT, active INTEGER CHECK(active IN(0,1)), company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 user_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, work_contact_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, parent_id INTEGER REFERENCES hr_employee(id) DEFERRABLE INITIALLY DEFERRED,
 department_id INTEGER REFERENCES hr_department(id) DEFERRABLE INITIALLY DEFERRED, job_id INTEGER REFERENCES hr_job(id) DEFERRABLE INITIALLY DEFERRED, job_title TEXT,
 version_id INTEGER, current_version_id INTEGER, write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE TABLE hr_expense (
 id INTEGER PRIMARY KEY, name TEXT, date TEXT, employee_id INTEGER REFERENCES hr_employee(id) DEFERRABLE INITIALLY DEFERRED, department_id INTEGER REFERENCES hr_department(id) DEFERRABLE INITIALLY DEFERRED,
 manager_id INTEGER REFERENCES res_users(id) DEFERRABLE INITIALLY DEFERRED, company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
 product_id INTEGER REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED, product_uom_id INTEGER REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED, quantity TEXT, description TEXT,
 state TEXT, approval_state TEXT, approval_date TEXT, split_expense_origin_id INTEGER REFERENCES hr_expense(id) DEFERRABLE INITIALLY DEFERRED,
 currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, company_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, currency_rate TEXT,
 tax_amount_currency TEXT, tax_amount TEXT, total_amount_currency TEXT, total_amount TEXT,
 untaxed_amount_currency TEXT, untaxed_amount TEXT, amount_residual TEXT, price_unit TEXT,
 journal_id INTEGER REFERENCES account_journal(id) DEFERRABLE INITIALLY DEFERRED, payment_method_line_id INTEGER REFERENCES account_payment_method_line(id) DEFERRABLE INITIALLY DEFERRED,
 existing_bill_id INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED, account_move_id INTEGER REFERENCES account_move(id) DEFERRABLE INITIALLY DEFERRED, payment_mode TEXT,
 vendor_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED, account_id INTEGER REFERENCES account_account(id) DEFERRABLE INITIALLY DEFERRED, analytic_distribution TEXT,
 expense_job_position_limit_amount TEXT, expense_job_position_limit_amount_currency TEXT,
 is_expense_exceeding_job_position_limit INTEGER CHECK(is_expense_exceeding_job_position_limit IN(0,1)),
 write_date TEXT, fetched_at TEXT NOT NULL
);
CREATE INDEX hr_expense_company_date_idx ON hr_expense(company_id,date);
CREATE INDEX hr_expense_employee_idx ON hr_expense(employee_id,date);
CREATE INDEX hr_expense_move_idx ON hr_expense(account_move_id);
CREATE TABLE expense_tax (
 expense_id INTEGER NOT NULL REFERENCES hr_expense(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 tax_id INTEGER NOT NULL REFERENCES account_tax(id) DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(expense_id,tax_id)
);
CREATE TABLE hr_expense_product_job_position_limit (
 id INTEGER PRIMARY KEY, sequence INTEGER, product_id INTEGER NOT NULL REFERENCES product_product(id) DEFERRABLE INITIALLY DEFERRED,
 company_currency_id INTEGER REFERENCES res_currency(id) DEFERRABLE INITIALLY DEFERRED, limit_amount TEXT NOT NULL, write_date TEXT
);
CREATE TABLE hr_expense_limit_job_rel (
 limit_id INTEGER NOT NULL REFERENCES hr_expense_product_job_position_limit(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
 job_id INTEGER NOT NULL REFERENCES hr_job(id) DEFERRABLE INITIALLY DEFERRED,
 PRIMARY KEY(limit_id,job_id)
);
ALTER TABLE product_template ADD COLUMN can_be_expensed INTEGER CHECK(can_be_expensed IN(0,1));
ALTER TABLE account_move_line ADD COLUMN expense_id INTEGER REFERENCES hr_expense(id) DEFERRABLE INITIALLY DEFERRED;
ALTER TABLE account_move ADD COLUMN bill_paid_by_employee INTEGER CHECK(bill_paid_by_employee IN(0,1));
DELETE FROM sync_cursor WHERE model IN ('hr.department','hr.job','hr.employee','hr.expense','hr.expense.product.job.position.limit','product.template','account.move.line','account.move');
PRAGMA user_version = 19;
COMMIT;
