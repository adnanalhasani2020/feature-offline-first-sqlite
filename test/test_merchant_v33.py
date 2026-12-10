from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS

class MerchantV33Test(unittest.TestCase):
    def test_loyalty_channels_and_coupon_links(self):
        with closing(sqlite3.connect(':memory:')) as db:
            db.executescript((ASSETS / 'schema_v1.sql').read_text())
            for v in range(1,32):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_currency(id,name) VALUES(1,'YER');
                INSERT INTO res_company(id,name,currency_id) VALUES(1,'Shop',1);
                INSERT INTO res_partner(id,name) VALUES(1,'Buyer');
                INSERT INTO loyalty_program(id,name,program_type) VALUES(1,'Old points','loyalty');
                INSERT INTO loyalty_card(id,program_id,partner_id,points,fetched_at) VALUES(1,1,1,'25','2026-12-10');
            """)
            db.executescript((ASSETS / 'migrate_v32_to_v33.sql').read_text())
            self.assertEqual(db.execute('SELECT points FROM loyalty_card WHERE id=1').fetchone(),('25',))
            db.executescript("""
                UPDATE loyalty_program SET sale_ok=1,pos_ok=1,ecommerce_ok=0 WHERE id=1;
                UPDATE loyalty_card SET code='CARD1' WHERE id=1;
                INSERT INTO pos_config(id,name,company_id) VALUES(1,'Till',1);
                INSERT INTO loyalty_program_pos_config_rel(program_id,config_id) VALUES(1,1);
                INSERT INTO loyalty_program_partner_rel(program_id,partner_id) VALUES(1,1);
            """)
            self.assertEqual(db.execute('SELECT code FROM loyalty_card WHERE id=1').fetchone(),('CARD1',))
            self.assertEqual(db.execute('SELECT pos_ok,ecommerce_ok FROM loyalty_program').fetchone(),(1,0))
            self.assertEqual(db.execute('SELECT config_id FROM loyalty_program_pos_config_rel').fetchone(),(1,))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(),(33,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(),[])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(),('ok',))
