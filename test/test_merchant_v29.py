from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV29Test(unittest.TestCase):
    def test_receivable_scope_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,29):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_currency(id,name) VALUES(1,'YER');
                INSERT INTO res_company(id,name,currency_id,account_credit_limit) VALUES(1,'Shop A',1,'50000'),(2,'Shop B',1,'10000');
                INSERT INTO res_partner(id,name) VALUES(1,'Customer');
                INSERT INTO partner_receivable_payable_snapshot(partner_id,context_company_id,root_company_id,currency_id,credit,debit,fetched_at)
                    VALUES(1,1,1,1,'2500.50','0','2026-12-09'),(1,2,2,1,'900','0','2026-12-09');
                INSERT INTO account_account(id,name,account_type,code) VALUES(1,'Receivable','asset_receivable','LEGACY');
                INSERT INTO account_company_snapshot(account_id,context_company_id,root_company_id,code,fetched_at)
                    VALUES(1,1,1,'1101','2026-12-09'),(1,2,2,'1201','2026-12-09');
            """)
            self.assertEqual(db.execute('SELECT credit FROM partner_receivable_payable_snapshot ORDER BY context_company_id').fetchall(), [('2500.50',),('900',)])
            self.assertEqual(db.execute('SELECT code FROM account_company_snapshot ORDER BY context_company_id').fetchall(), [('1101',),('1201',)])
            self.assertEqual(db.execute('SELECT code FROM account_account').fetchone(), ('LEGACY',))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (29,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
