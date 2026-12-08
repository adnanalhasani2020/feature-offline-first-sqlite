from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV21Test(unittest.TestCase):
    def test_pos_configuration_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,21):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop');
                INSERT INTO account_cash_rounding(id,name,rounding,company_id) VALUES(1,'Cash','0.05',1);
                INSERT INTO pos_preset(id,name,is_return) VALUES(1,'Returns',1);
                INSERT INTO pos_config(id,name,company_id,rounding_method,default_preset_id,manual_discount) VALUES(1,'Register',1,1,1,0);
                INSERT INTO pos_bill(id,name,value) VALUES(1,'100','100');
                INSERT INTO pos_config_bill_rel VALUES(1,1);
                INSERT INTO pos_config_preset_rel VALUES(1,1);
            """)
            self.assertEqual(db.execute('SELECT rounding_method,manual_discount FROM pos_config').fetchone(), (1,0))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (21,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
