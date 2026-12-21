"""Opt-in routing for one to four tools. The model has no actions or business data."""
import http.client
import json
import os
from pathlib import Path
import subprocess
import threading
import time
from urllib.parse import urlsplit

TOOLS = {
    'dailyBrief': 'ملخص المهام المفتوحة للمتجر',
    'expiry': 'صلاحية المنتجات', 'catalog': 'إدارة الأصناف والأسعار',
    'stock': 'الجرد والمخزون', 'orders': 'طلبات العملاء',
    'invoices': 'فواتير مشترياتي', 'payments': 'مدفوعاتي',
    'statement': 'كشف حساب تاجر', 'shopping': 'التسوق',
    'voucherReport': 'تقرير السندات', 'receivables': 'ديون العملاء',
    'family': 'تفويضات الأسرة', 'credit': 'حدود الائتمان', 'stores': 'المتاجر وفتح الحساب',
    'customerOverview': 'أرصدتي لدى التجار', 'profitSummary': 'الأرباح والخسائر',
}
_LOCK = threading.Lock()
_USAGE = {}


def _reserve(uid, db, now):
    # Per worker only. The allowlist bounds the number of keys.
    with _LOCK:
        key = (db, uid)
        recent = [stamp for stamp in _USAGE.get(key, ()) if now - stamp < 60]
        if len(recent) >= 5:
            return False
        _USAGE[key] = recent + [now]
        return True


def _keys(items):
    if (isinstance(items, list) and 1 <= len(items) <= 4
            and all(isinstance(item, str) and item in TOOLS for item in items)
            and len(set(items)) == len(items)):
        return ','.join(items)
    return None


def _agent(python, url, key, model, text):
    # Run the pinned SDK outside Odoo. Only the approved text and provider settings cross this boundary.
    script = Path(__file__).resolve().parent.parent / 'agents' / 'route.py'
    if not os.path.isabs(python) or not script.is_file() or not url.endswith('/chat/completions'):
        return None
    data = {'url': url, 'key': key, 'model': model, 'tools': TOOLS, 'text': text}
    result = subprocess.run(
        [python, '-I', str(script)], input=json.dumps(data).encode(),
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=18,
        env={'LANG': 'C.UTF-8', 'PATH': os.defpath}, check=False,
    )
    if result.returncode or len(result.stdout) > 512:
        return None
    return _keys(json.loads(result.stdout))


def suggest(text, db, uid):
    if not isinstance(text, str) or not text.strip() or len(text) > 500:
        return None
    if not db or db != os.getenv('MATJARI_ROUTER_DB') or not isinstance(uid, int) or uid <= 0:
        return None
    allowed = os.getenv('MATJARI_ROUTER_USERS', '').split(',')
    if str(uid) not in {value.strip() for value in allowed}:
        return None
    key = os.getenv('MATJARI_ROUTER_KEY')
    model = os.getenv('MATJARI_ROUTER_MODEL')
    if not key or not model:
        return None
    connection = None
    try:
        url = urlsplit(os.getenv('MATJARI_ROUTER_URL', ''))
        if (url.scheme != 'https' or not url.hostname or url.username is not None or
                url.password is not None or url.query or url.fragment or not url.path.startswith('/')):
            return None
        if not _reserve(uid, db, time.monotonic()):
            return None
        python = os.getenv('MATJARI_ROUTER_AGENT_PYTHON')
        if python is not None:
            # A failed agent never triggers another provider call.
            return _agent(python, url.geturl(), key, model, text.strip())
        payload = {
            'model': model, 'max_tokens': 32, 'temperature': 0,
            'messages': [
                {'role': 'system', 'content': 'Choose 1 to 4 distinct tool keys in order for the Arabic request. '
                 'Return exact keys separated by commas or none if unclear. No explanations. '
                 + json.dumps(TOOLS, ensure_ascii=False)},
                {'role': 'user', 'content': text.strip()},
            ],
        }
        connection = http.client.HTTPSConnection(url.hostname, url.port, timeout=8)
        connection.request('POST', url.path, body=json.dumps(payload, ensure_ascii=False).encode(),
                           headers={'Content-Type': 'application/json', 'Authorization': 'Bearer ' + key})
        response = connection.getresponse()
        if response.status != 200:
            return None
        body = response.read(16385)
        if len(body) > 16384:
            return None
        value = json.loads(body)['choices'][0]['message']['content']
        if isinstance(value, str) and len(value) <= 120:
            keys = [item.strip() for item in value.split(',')]
            return _keys(keys)
    except (subprocess.TimeoutExpired, OSError, ValueError, TypeError, KeyError, IndexError, http.client.HTTPException, RecursionError):
        return None
    finally:
        if connection is not None:
            connection.close()
    return None
