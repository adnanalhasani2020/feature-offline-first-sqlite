from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV12Test(unittest.TestCase):
    def test_loyalty_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,12):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO loyalty_program(id,name,program_type) VALUES(1,'Rewards','loyalty');
                INSERT INTO loyalty_rule(id,program_id,minimum_qty,reward_point_amount) VALUES(1,1,2,'1.50');
                INSERT INTO loyalty_reward(id,program_id,reward_type,required_points) VALUES(1,1,'discount','10');
                INSERT INTO res_partner(id,name) VALUES(1,'Customer');
                INSERT INTO loyalty_card(id,program_id,partner_id,points,fetched_at) VALUES(1,1,1,'12.50','2026-12-08');
                INSERT INTO loyalty_history(id,card_id,description,issued,points_changed_date) VALUES(1,1,'Earned','12.50','2026-12-08');
            """)
            self.assertEqual(db.execute('SELECT points FROM loyalty_card').fetchone(), ('12.50',))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (12,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            with self.assertRaises(sqlite3.IntegrityError):
                db.executescript((ASSETS / 'migrate_v11_to_v12.sql').read_text())
