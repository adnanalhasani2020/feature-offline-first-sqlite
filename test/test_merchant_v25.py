from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV25Test(unittest.TestCase):
    def test_discuss_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,25):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop');
                INSERT INTO res_partner(id,name) VALUES(1,'Trader');
                INSERT INTO discuss_channel(id,name,channel_type,fetched_at) VALUES(1,'Orders','channel','2026-12-08');
                INSERT INTO mail_message(id,model,res_id,author_id,body,fetched_at) VALUES(1,'discuss.channel',1,1,'Order update','2026-12-08');
                INSERT INTO mail_message(id,model,res_id,parent_id,fetched_at) VALUES(2,'discuss.channel',1,1,'2026-12-08');
                INSERT INTO discuss_channel_member(id,channel_id,partner_id) VALUES(1,1,1);
                INSERT INTO mail_notification(id,mail_message_id,res_partner_id,is_read) VALUES(1,1,1,0);
                INSERT INTO mail_message_reaction(id,message_id,content,partner_id) VALUES(1,1,'ok',1);
                INSERT INTO mail_activity_type(id,name) VALUES(1,'Call');
                INSERT INTO mail_activity(id,res_model,res_id,activity_type_id,date_deadline,fetched_at) VALUES(1,'sale.order',2,1,'2026-12-10','2026-12-08');
            """)
            self.assertEqual(db.execute('SELECT parent_id FROM mail_message WHERE id=2').fetchone(), (1,))
            self.assertEqual(db.execute('SELECT is_read FROM mail_notification').fetchone(), (0,))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (25,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
