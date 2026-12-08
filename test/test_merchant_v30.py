from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV30Test(unittest.TestCase):
    def test_retail_price_history_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,30):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_currency(id,name) VALUES(1,'YER');
                INSERT INTO res_company(id,name,currency_id) VALUES(1,'Shop',1);
                INSERT INTO res_partner(id,name) VALUES(1,'Buyer');
                INSERT INTO product_template(id,name) VALUES(1,'Rice');
                INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
                INSERT INTO product_pricelist(id,name,currency_id,company_id) VALUES(1,'Retail',1,1),(2,'Wholesale',1,1);
                INSERT INTO res_partner_company_settings(partner_id,company_id,fetched_at,specific_property_product_pricelist,property_product_pricelist)
                    VALUES(1,1,'2026-12-09',2,2);
                INSERT INTO pos_config(id,name,company_id) VALUES(1,'Till',1);
                INSERT INTO pos_order(id,name,company_id,config_id,state,currency_id) VALUES(1,'P1',1,1,'paid',1),(2,'P2',1,1,'draft',1);
                INSERT INTO pos_order_line(id,order_id,product_id,name,qty,price_unit,total_cost,margin,is_total_cost_computed)
                    VALUES(1,1,1,'L1','2','500','800','200',1),(2,2,1,'L2','1','500',NULL,NULL,0);
            """)
            self.assertEqual(db.execute('SELECT price_unit,margin FROM retail_pos_product_price_history').fetchall(), [('500','200')])
            self.assertEqual(db.execute('SELECT property_product_pricelist FROM res_partner_company_settings').fetchone(), (2,))
            self.assertEqual(db.execute('SELECT count(*) FROM retail_billed_product_price_history').fetchone(), (0,))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (30,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
