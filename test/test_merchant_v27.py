from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV27Test(unittest.TestCase):
    def test_project_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,27):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop');
                INSERT INTO project_project(id,name,company_id,allow_timesheets,allow_billable,fetched_at)
                    VALUES(1,'Maintenance',1,1,1,'2026-12-08');
                INSERT INTO project_task_type(id,name) VALUES(1,'In Progress');
                INSERT INTO project_milestone(id,name,project_id) VALUES(1,'Delivery',1);
                INSERT INTO project_task(id,name,project_id,stage_id,milestone_id,allocated_hours,fetched_at)
                    VALUES(1,'Repair',1,1,1,'4.5','2026-12-08');
                INSERT INTO project_task(id,name,project_id,parent_id,fetched_at)
                    VALUES(2,'Inspection',1,1,'2026-12-08');
                INSERT INTO project_task_type_rel VALUES(1,1);
                INSERT INTO task_dependencies_rel VALUES(1,2);
                INSERT INTO account_analytic_line(id,date,amount,unit_amount,project_id,task_id,company_id)
                    VALUES(1,'2026-12-08','-20.25','1.5',1,2,1);
            """)
            self.assertEqual(db.execute('SELECT project_id,task_id,unit_amount FROM account_analytic_line').fetchone(), (1,2,'1.5'))
            self.assertEqual(db.execute('SELECT right_id FROM task_dependencies_rel WHERE left_id=1').fetchone(), (2,))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (27,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
