part of 'assistant_chat.dart';

const briefFields = ['requested', 'accepted', 'incoming', 'review', 'accounting', 'expiry'];

/// Only recent dialogue and layout keys, never account choices or ERP values.
List<String> assistantContext(List<AssistantTurn> turns) {
  final recent = <String>[];
  for (final turn in turns.reversed) {
    final question = turn.question;
    final layout = turn.layout;
    if (question != null && !question.startsWith('اخترت ') && question.length <= 500) {
      recent.add(question);
    } else if (turn.tool != null) {
      recent.add('panel=${turn.tool!.name}');
    } else if (layout != null) {
      final keys = [...layout.fields, ...layout.actions.map((a) => a.name)];
      if (keys.isNotEmpty) recent.add('shown=${keys.join(",")}');
      if (layout.text.isNotEmpty && recent.length < 3) {
        recent.add('assistant: ${layout.text.substring(0, layout.text.length > 300 ? 300 : layout.text.length)}');
      }
    }
    if (recent.length >= 4) break;
  }
  return recent.reversed.toList();
}

class AssistantLayout {
  final String text;
  final List<String> fields;
  final List<MerchantAssistantTool> actions;
  final MerchantAssistantTool? panel;
  const AssistantLayout._(this.text, this.fields, this.actions, this.panel);

  static AssistantLayout? parse(Object? data, AssistantService service) {
    if (data is! Map || data.keys.any((key) => !(const {'text','fields','actions','panel'}).contains(key))) return null;
    final text = data['text'], fields = data['fields'], actions = data['actions'], name = data['panel'];
    if (text is! String || text.length > 600 || fields is! List || fields.length > 6 ||
        fields.any((key) => !briefFields.contains(key)) || fields.toSet().length != fields.length ||
        (fields.isNotEmpty && service is! OdooDiscuss) || actions is! List || actions.length > 4 ||
        (name != null && name is! String)) return null;
    final panel = assistantSuggestion(name as String?, service);
    if (name != null && panel == null || name == 'dailyBrief' && fields.isNotEmpty) return null;
    final buttons = <MerchantAssistantTool>{};
    for (final key in actions) {
      if (key is! String) return null;
      final tool = assistantSuggestion(key, service);
      if (tool == null || tool == panel || !buttons.add(tool)) return null;
    }
    if (text.trim().isEmpty && panel == null && fields.isEmpty && buttons.isEmpty) return null;
    return AssistantLayout._(text.trim(), List<String>.from(fields), buttons.toList(), panel);
  }
}
