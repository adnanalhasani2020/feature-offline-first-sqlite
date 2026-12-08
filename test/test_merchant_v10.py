from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV10Test(unittest.TestCase):
    def test_upgrade_and_company_isolation(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in (7, 8, 9):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'A'),(2,'B');
                INSERT INTO product_category(id,name) VALUES(1,'Food');
                INSERT INTO product_template(id,name,categ_id) VALUES(1,'Tea',1);
                INSERT INTO product_category_company_settings(category_id,company_id,property_cost_method,fetched_at)
                    VALUES(1,1,'standard','2026-12-08'),(1,2,'average','2026-12-08');
                INSERT INTO stock_route(id,name) VALUES(1,'Buy');
                INSERT INTO stock_route_product VALUES(1,1);
                INSERT INTO res_partner(id,name) VALUES(1,'Customer');
                INSERT INTO res_partner_category(id,name) VALUES(1,'Retail');
                INSERT INTO res_partner_res_partner_category_rel VALUES(1,1);
                INSERT INTO product_template_image_cache VALUES(1,NULL,'2026-12-08',NULL);
            """)
            self.assertEqual(db.execute('SELECT property_cost_method FROM product_category_company_settings ORDER BY company_id').fetchall(), [('standard',),('average',)])
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (10,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            with self.assertRaises(sqlite3.IntegrityError):
                db.executescript((ASSETS / 'migrate_v9_to_v10.sql').read_text())
