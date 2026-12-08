from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV14Test(unittest.TestCase):
    def test_valuation_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,14):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop'),(2,'Other');
                INSERT INTO product_template(id,name) VALUES(1,'Tea');
                INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
                INSERT INTO product_value(id,product_id,company_id,value,date) VALUES(1,1,1,'15.25','2026-12-08');
                INSERT INTO product_valuation_snapshot(product_id,company_id,avg_cost,fetched_at)
                    VALUES(1,1,'15.25','2026-12-08'),(1,2,'20.00','2026-12-08');
                INSERT INTO stock_landed_cost(id,company_id,amount_total) VALUES(1,1,'5.00');
                INSERT INTO stock_landed_cost_lines(id,cost_id,product_id,price_unit) VALUES(1,1,1,'5.00');
                INSERT INTO stock_valuation_adjustment_lines(id,cost_id,cost_line_id,product_id,additional_landed_cost) VALUES(1,1,1,1,'5.00');
            """)
            self.assertEqual(db.execute('SELECT avg_cost FROM product_valuation_snapshot ORDER BY company_id').fetchall(), [('15.25',),('20.00',)])
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (14,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            with self.assertRaises(sqlite3.IntegrityError):
                db.executescript((ASSETS / 'migrate_v13_to_v14.sql').read_text())
