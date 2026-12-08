from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV16Test(unittest.TestCase):
    def test_security_metadata_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,16):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop'),(2,'Other');
                INSERT INTO res_partner(id,name) VALUES(1,'User');
                INSERT INTO res_users(id,partner_id,company_id) VALUES(1,1,1);
                INSERT INTO res_company_users_rel VALUES(1,1),(1,2);
                INSERT INTO res_groups(id,name) VALUES(1,'Sales'),(2,'Inventory');
                INSERT INTO res_groups_users_rel VALUES(1,1);
                INSERT INTO res_groups_implied_rel VALUES(1,2);
                INSERT INTO ir_model(id,name,model) VALUES(1,'Sales','sale.order');
                INSERT INTO ir_access(id,name,model_id,group_id,operation,kind) VALUES(1,'Read sales',1,1,'r','permission');
                INSERT INTO model_capability_snapshot VALUES(1,1,'sale.order',1,0,0,0,'2026-12-08','2026-12-09');
                INSERT INTO model_capability_snapshot VALUES(1,2,'sale.order',0,0,0,0,'2026-12-08','2026-12-09');
            """)
            self.assertEqual(db.execute('SELECT can_read FROM model_capability_snapshot ORDER BY company_id').fetchall(), [(1,),(0,)])
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (16,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            with self.assertRaises(sqlite3.IntegrityError):
                db.executescript((ASSETS / 'migrate_v15_to_v16.sql').read_text())
