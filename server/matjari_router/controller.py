from odoo import http
from odoo.http import request

from .provider import suggest
from .knowledge import answer


class ToolRouter(http.Controller):
    @http.route('/matjari_router/v1/suggest', type='jsonrpc', auth='user', methods=['POST'])
    def suggest_tool(self, text):
        # No elevated access or business records go into the provider call.
        tool = suggest(text, request.env.cr.dbname, request.env.uid)
        return {'tool': tool}

    @http.route('/matjari_router/v1/compose', type='jsonrpc', auth='user', methods=['POST'])
    def compose_reply(self, text, context_lines=None):
        from .conversation import compose
        return {'layout': answer(text) or compose(text, context_lines or [], request.env.cr.dbname, request.env.uid)}

    @http.route('/matjari_router/v1/gemini', type='jsonrpc', auth='user', methods=['POST'])
    def google_reply(self, text, shopping=False):
        from .conversation import gemini
        return {'value': (None if shopping else answer(text)) or gemini(text, request.env.cr.dbname, request.env.uid, shopping)}

from . import mobile_sale
