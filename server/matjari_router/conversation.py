"""Local-only layout planner. No ORM, arbitrary URLs, write calls or model-provided totals."""
import http.client
import json
import os
import time

from .provider import TOOLS, _reserve

FIELDS = {
    'requested': 'طلبات جديدة', 'accepted': 'طلبات موافق عليها',
    'incoming': 'طلبات فتح حساب', 'review': 'سندات تحتاج ردا',
    'accounting': 'سندات تنتظر المحاسبة', 'expiry': 'أرصدة قريبة الانتهاء',
}


def _subset(values, allowed, limit):
    return (isinstance(values, list) and len(values) <= limit
            and all(isinstance(x, str) and x in allowed for x in values)
            and len(set(values)) == len(values))


def layout(data):
    if not isinstance(data, dict) or data.keys() - {'text', 'fields', 'actions', 'panel'}:
        return None
    text = data.get('text', '')
    fields = data.get('fields', [])
    actions = data.get('actions', [])
    panel = data.get('panel')
    if (not isinstance(text, str) or len(text) > 600
            or not _subset(fields, FIELDS, 6) or not _subset(actions, TOOLS, 4)
            or (panel is not None and (not isinstance(panel, str) or panel not in TOOLS
                                       or panel in actions or (fields and panel == 'dailyBrief')))
            or not (text.strip() or fields or actions or panel)):
        return None
    return dict(text=text.strip(), fields=fields, actions=actions, panel=panel)


def compose(text, context, db, uid):
    key = os.getenv('MATJARI_CHAT_KEY')
    if (not key or not db or db != os.getenv('MATJARI_ROUTER_DB')
            or not uid or str(uid) not in os.getenv('MATJARI_CHAT_USERS', '').split(',')
            or not isinstance(text, str) or not text.strip() or len(text) > 500
            or not isinstance(context, list) or len(context) > 4
            or any(not isinstance(x, str) or len(x) > 500 for x in context)
            or not _reserve(uid, db, time.monotonic())):
        return None
    prompt = (
        'You are Matjari. Reply in Arabic as one JSON object. '
        'text: brief reply or clarification. Never invent figures or claim actions. '
        'fields: ordered array of live open queue counters from '
        + json.dumps(FIELDS, ensure_ascii=False) +
        '. panel: one tool key to display inline, actions: up to four different related tool keys. '
        'Omit irrelevant keys. Available tools: ' + json.dumps(TOOLS, ensure_ascii=False) +
        '. No ids, code or arguments. For example {"text":"طلباتك الحالية","fields":["requested","accepted"],"actions":["orders"]}.'
    )
    payload = dict(model='matjari', temperature=0, max_tokens=220,
                   response_format={'type': 'json_object'},
                   messages=[{'role': 'system', 'content': prompt},
                             {'role': 'user', 'content': json.dumps(
                                 dict(previous=context, question=text), ensure_ascii=False)}])
    conn = http.client.HTTPConnection('127.0.0.1', 18081, timeout=20)
    try:
        conn.request('POST', '/v1/chat/completions', json.dumps(payload).encode(),
                     {'Content-Type': 'application/json', 'Authorization': 'Bearer ' + key})
        response = conn.getresponse()
        if response.status != 200:
            return None
        raw = response.read(16385)
        if len(raw) <= 16384:
            return layout(json.loads(json.loads(raw)['choices'][0]['message']['content']))
    except (OSError, ValueError, TypeError, KeyError, IndexError, http.client.HTTPException, RecursionError):
        return None
    finally:
        conn.close()


def gemini(text, db, uid, shopping=False):
    key=os.getenv('MATJARI_GEMINI_KEY')
    if (not key or db!=os.getenv('MATJARI_ROUTER_DB') or uid!=2 or not isinstance(text,str)
            or not text.strip() or len(text)>500 or not _reserve(uid,db,time.monotonic())):
        return None
    prompt=('Extract products into JSON {"items":[{"name":"سكر","qty":2}]}. No prices. Use Arabic names.' if shopping else
            'Reply in Arabic in JSON {"text":"...","fields":[],"actions":[],"panel":null}. '
            'Never claim to perform transactions or know live figures. Optional panel and actions use keys from '
            +json.dumps(TOOLS,ensure_ascii=False)+'; fields use keys from '+json.dumps(FIELDS,ensure_ascii=False))
    body={'systemInstruction':{'parts':[{'text':prompt}]},'contents':[{'parts':[{'text':text}]}],
          'generationConfig':{'responseMimeType':'application/json','temperature':0,'maxOutputTokens':2048}}
    conn=http.client.HTTPSConnection('generativelanguage.googleapis.com',timeout=19)
    try:
        conn.request('POST','/v1beta/models/gemini-2.5-flash:generateContent',json.dumps(body).encode(),
                     {'Content-Type':'application/json','x-goog-api-key':key})
        response=conn.getresponse()
        if response.status!=200:
            return None
        data=json.loads(json.loads(response.read(65536))['candidates'][0]['content']['parts'][-1]['text'])
        if not shopping:
            return layout(data)
        items=data['items']
        if isinstance(items,list) and 0<len(items)<=20 and all(
            isinstance(x['name'],str) and 0<len(x['name'].strip())<=100 and type(x['qty']) is int and 0<x['qty']<=9999 for x in items):
            return [{'name':x['name'],'qty':x['qty']} for x in items]
    except (OSError, ValueError, TypeError, KeyError, IndexError, http.client.HTTPException, RecursionError):
        return None
    finally:
        conn.close()
