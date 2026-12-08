from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV20Test(unittest.TestCase):
    def test_storage_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,20):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop');
                INSERT INTO product_removal(id,name,method) VALUES(1,'FIFO','fifo');
                INSERT INTO stock_storage_category(id,name,company_id,max_weight) VALUES(1,'Shelf',1,'100');
                INSERT INTO stock_location(id,name,company_id,removal_strategy_id) VALUES(1,'Room',1,1);
                INSERT INTO stock_location(id,name,company_id,location_id,storage_category_id) VALUES(2,'Shelf',1,1,1);
                INSERT INTO product_template(id,name) VALUES(1,'Tea');
                INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
                INSERT INTO stock_storage_category_capacity(id,storage_category_id,product_id,quantity) VALUES(1,1,1,'20');
                INSERT INTO stock_putaway_rule(id,product_id,location_in_id,location_out_id,company_id) VALUES(1,1,1,2,1);
            """)
            self.assertEqual(db.execute('SELECT quantity FROM stock_storage_category_capacity').fetchone(), ('20',))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (20,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
