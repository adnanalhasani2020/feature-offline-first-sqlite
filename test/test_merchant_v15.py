from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV15Test(unittest.TestCase):
    def test_bank_and_cash_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,15):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop');
                INSERT INTO account_bank_statement(id,name,company_id,balance_start,balance_end,balance_end_real,fetched_at)
                    VALUES(1,'Cash',1,'100','150','148','2026-12-08');
                INSERT INTO pos_config(id,name,company_id) VALUES(1,'Register',1);
                INSERT INTO pos_session(id,config_id,company_id,bank_statement_id,opening_balance,closing_balance,closing_difference)
                    VALUES(1,1,1,1,'100','148','-2');
                INSERT INTO account_reconcile_model(id,name,company_id) VALUES(1,'Fees',1);
                INSERT INTO account_reconcile_model_line(id,model_id,company_id,amount_type,amount_string) VALUES(1,1,1,'fixed','2');
            """)
            self.assertEqual(db.execute('SELECT closing_difference FROM pos_session').fetchone(), ('-2',))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (15,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            with self.assertRaises(sqlite3.IntegrityError):
                db.executescript((ASSETS / 'migrate_v14_to_v15.sql').read_text())
