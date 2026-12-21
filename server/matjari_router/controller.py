from odoo import http
from odoo.http import request

from .provider import suggest


class ToolRouter(http.Controller):
    @http.route('/matjari_router/v1/suggest', type='jsonrpc', auth='user', methods=['POST'])
    def suggest_tool(self, text):
        # No elevated access or business records go into the provider call.
        tool = suggest(text, request.env.cr.dbname, request.env.uid)
        return {'tool': tool}
