import 'nt4_type.dart';
import 'widget_plugin.dart';

enum RuntimePropertyType { color, choice, number, text, boolean }

/// Declarative editable property exposed ONLY by Tier 2 runtime JSON widgets
/// (Dart widgets retain full custom layout control via `getEditProperties`).
class RuntimePropertySpec {
  final String key;
  final String label;
  final RuntimePropertyType type;
  final Object? defaultValue;
  final List<String> choices;

  const RuntimePropertySpec({
    required this.key,
    required this.label,
    required this.type,
    this.defaultValue,
    this.choices = const [],
  });

  factory RuntimePropertySpec.fromJson(Map<String, dynamic> json) {
    final key = json['key'];
    final label = json['label'];
    final rawType = json['type'];
    if (key is! String || key.isEmpty) {
      throw const FormatException(
        'RuntimePropertySpec requires non-empty "key"',
      );
    }
    if (label is! String || label.isEmpty) {
      throw const FormatException(
        'RuntimePropertySpec requires non-empty "label"',
      );
    }
    final type = switch (rawType) {
      'color' => RuntimePropertyType.color,
      'choice' => RuntimePropertyType.choice,
      'number' => RuntimePropertyType.number,
      'boolean' || 'bool' => RuntimePropertyType.boolean,
      'text' || 'string' || null => RuntimePropertyType.text,
      _ => throw FormatException('Unsupported property type: $rawType'),
    };
    final rawChoices = json['choices'];
    final choices = rawChoices is List
        ? rawChoices.whereType<String>().toList()
        : const <String>[];

    return RuntimePropertySpec(
      key: key,
      label: label,
      type: type,
      defaultValue: json['default'],
      choices: choices,
    );
  }

  Map<String, dynamic> toJson() => {
    'key': key,
    'label': label,
    'type': type.name,
    if (defaultValue != null) 'default': defaultValue,
    if (choices.isNotEmpty) 'choices': choices,
  };
}

enum RuntimeNodeType {
  box,
  row,
  column,
  text,
  progress,
  button,
  toggle,
}

enum RuntimeActionType { publishValue, toggleBoolean }

class RuntimeActionSpec {
  final RuntimeActionType type;
  final Object? value;
  final String? subtopic;

  const RuntimeActionSpec({
    required this.type,
    this.value,
    this.subtopic,
  });

  factory RuntimeActionSpec.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'];
    final type = switch (rawType) {
      'publish' || 'publish_value' => RuntimeActionType.publishValue,
      'toggle' || 'toggle_boolean' => RuntimeActionType.toggleBoolean,
      _ => throw FormatException('Unsupported runtime action: $rawType'),
    };
    return RuntimeActionSpec(
      type: type,
      value: json['value'],
      subtopic: json['subtopic'] is String ? json['subtopic'] as String : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'type': switch (type) {
      RuntimeActionType.publishValue => 'publish',
      RuntimeActionType.toggleBoolean => 'toggle',
    },
    if (value != null) 'value': value,
    if (subtopic != null) 'subtopic': subtopic,
  };
}

/// Conditional visual override evaluated against the live NT4 topic value.
class RuntimeConditionRule {
  final Object? equalsValue;
  final double? min;
  final double? max;
  final String? color;
  final String? text;

  const RuntimeConditionRule({
    this.equalsValue,
    this.min,
    this.max,
    this.color,
    this.text,
  });

  factory RuntimeConditionRule.fromJson(Map<String, dynamic> json) =>
      RuntimeConditionRule(
        equalsValue: json['equals'],
        min: json['min'] is num ? (json['min'] as num).toDouble() : null,
        max: json['max'] is num ? (json['max'] as num).toDouble() : null,
        color: json['color'] is String ? json['color'] as String : null,
        text: json['text'] is String ? json['text'] as String : null,
      );

  bool matches(Object? liveValue) {
    if (equalsValue != null && liveValue != equalsValue) {
      return false;
    }
    if (min != null) {
      if (liveValue is! num || liveValue.toDouble() < min!) {
        return false;
      }
    }
    if (max != null) {
      if (liveValue is! num || liveValue.toDouble() > max!) {
        return false;
      }
    }
    return equalsValue != null || min != null || max != null;
  }

  Map<String, dynamic> toJson() => {
    if (equalsValue != null) 'equals': equalsValue,
    if (min != null) 'min': min,
    if (max != null) 'max': max,
    if (color != null) 'color': color,
    if (text != null) 'text': text,
  };
}

/// AOT-safe declarative UI node rendered by Elastic without JIT or WebView bloat.
class RuntimeNodeSpec {
  final RuntimeNodeType type;
  final String? text;
  final String? subtopic;
  final String? color;
  final double? padding;
  final double? borderRadius;
  final double? fontSize;
  final double min;
  final double max;
  final List<RuntimeConditionRule> rules;
  final RuntimeActionSpec? action;
  final List<RuntimeNodeSpec> children;

  const RuntimeNodeSpec({
    required this.type,
    this.text,
    this.subtopic,
    this.color,
    this.padding,
    this.borderRadius,
    this.fontSize,
    this.min = 0.0,
    this.max = 1.0,
    this.rules = const [],
    this.action,
    this.children = const [],
  });

  factory RuntimeNodeSpec.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'];
    final type = switch (rawType) {
      'box' || 'container' => RuntimeNodeType.box,
      'row' => RuntimeNodeType.row,
      'column' => RuntimeNodeType.column,
      'text' => RuntimeNodeType.text,
      'progress' || 'bar' => RuntimeNodeType.progress,
      'button' => RuntimeNodeType.button,
      'toggle' => RuntimeNodeType.toggle,
      _ => throw FormatException('Unsupported runtime node type: $rawType'),
    };

    final rawChildren = json['children'];
    final children = rawChildren is List
        ? rawChildren
              .whereType<Map<String, dynamic>>()
              .map(RuntimeNodeSpec.fromJson)
              .toList()
        : const <RuntimeNodeSpec>[];

    final rawRules = json['rules'];
    final rules = rawRules is List
        ? rawRules
              .whereType<Map<String, dynamic>>()
              .map(RuntimeConditionRule.fromJson)
              .toList()
        : const <RuntimeConditionRule>[];

    final rawAction = json['action'];
    final action = rawAction is Map<String, dynamic>
        ? RuntimeActionSpec.fromJson(rawAction)
        : null;

    return RuntimeNodeSpec(
      type: type,
      text: json['text'] is String ? json['text'] as String : null,
      subtopic: json['subtopic'] is String ? json['subtopic'] as String : null,
      color: json['color'] is String ? json['color'] as String : null,
      padding: json['padding'] is num
          ? (json['padding'] as num).toDouble()
          : null,
      borderRadius: json['border_radius'] is num
          ? (json['border_radius'] as num).toDouble()
          : null,
      fontSize: json['font_size'] is num
          ? (json['font_size'] as num).toDouble()
          : null,
      min: json['min'] is num ? (json['min'] as num).toDouble() : 0.0,
      max: json['max'] is num ? (json['max'] as num).toDouble() : 1.0,
      rules: rules,
      action: action,
      children: children,
    );
  }

  void collectSubtopics(Set<String> target) {
    if (subtopic != null && subtopic!.isNotEmpty) {
      target.add(subtopic!);
    }
    if (action?.subtopic != null && action!.subtopic!.isNotEmpty) {
      target.add(action!.subtopic!);
    }
    for (final child in children) {
      child.collectSubtopics(target);
    }
  }

  Map<String, dynamic> toJson() => {
    'type': type.name,
    if (text != null) 'text': text,
    if (subtopic != null) 'subtopic': subtopic,
    if (color != null) 'color': color,
    if (padding != null) 'padding': padding,
    if (borderRadius != null) 'border_radius': borderRadius,
    if (fontSize != null) 'font_size': fontSize,
    if (type == RuntimeNodeType.progress) ...{'min': min, 'max': max},
    if (rules.isNotEmpty) 'rules': rules.map((r) => r.toJson()).toList(),
    if (action != null) 'action': action!.toJson(),
    if (children.isNotEmpty)
      'children': children.map((c) => c.toJson()).toList(),
  };
}

/// Complete declarative runtime widget manifest loadable from local disk or
/// robot deploy storage without recompiling Elastic.
class RuntimeWidgetSpec {
  final String name;
  final Set<String> aliases;
  final bool isMultiTopic;
  final WidgetMatcher matcher;
  final double? minWidth;
  final double? minHeight;
  final double? defaultWidth;
  final double? defaultHeight;
  final List<RuntimePropertySpec> properties;
  final RuntimeNodeSpec layout;

  const RuntimeWidgetSpec({
    required this.name,
    this.aliases = const {},
    this.isMultiTopic = false,
    this.matcher = const WidgetMatcher(),
    this.minWidth,
    this.minHeight,
    this.defaultWidth,
    this.defaultHeight,
    this.properties = const [],
    required this.layout,
  });

  Set<String> get referencedSubtopics {
    final result = <String>{};
    layout.collectSubtopics(result);
    return result;
  }

  factory RuntimeWidgetSpec.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    if (name is! String || name.trim().isEmpty) {
      throw const FormatException(
        'RuntimeWidgetSpec requires non-empty "name"',
      );
    }

    final rawLayout = json['layout'];
    if (rawLayout is! Map<String, dynamic>) {
      throw const FormatException(
        'RuntimeWidgetSpec requires a "layout" object',
      );
    }

    final rawAliases = json['aliases'];
    final aliases = rawAliases is List
        ? rawAliases.whereType<String>().toSet()
        : const <String>{};

    final rawDataTypes = json['data_types'];
    final dataTypes = <NT4DataType>{};
    bool includeNumbers = json['include_numbers'] == true;
    bool includeViewable = json['include_viewable'] == true;
    if (rawDataTypes is List) {
      for (final entry in rawDataTypes.whereType<String>()) {
        switch (entry.toLowerCase()) {
          case 'number':
            includeNumbers = true;
          case 'viewable':
            includeViewable = true;
          case 'boolean':
          case 'bool':
            dataTypes.add(NT4DataType.boolean);
          case 'int':
          case 'int32':
            dataTypes.add(NT4DataType.int32);
          case 'float':
          case 'float32':
            dataTypes.add(NT4DataType.float32);
          case 'double':
          case 'float64':
            dataTypes.add(NT4DataType.float64);
          case 'string':
            dataTypes.add(NT4DataType.string);
          case 'json':
            dataTypes.add(NT4DataType.json);
          case 'raw':
            dataTypes.add(NT4DataType.raw);
        }
      }
    }

    final rawStructs = json['struct_schemas'];
    final structSchemas = rawStructs is List
        ? rawStructs.whereType<String>().toSet()
        : const <String>{};

    final rawSendables = json['sendable_types'];
    final sendableTypes = rawSendables is List
        ? rawSendables.whereType<String>().toSet()
        : const <String>{};

    final rawRequiredSubtopics = json['required_subtopics'];
    final requiredSubtopics = rawRequiredSubtopics is List
        ? rawRequiredSubtopics.whereType<String>().toList()
        : const <String>[];

    final rawAnySubtopics = json['any_of_subtopics'];
    final anyOfSubtopics = rawAnySubtopics is List
        ? rawAnySubtopics.whereType<String>().toList()
        : const <String>[];

    final rawProps = json['properties'];
    final properties = rawProps is List
        ? rawProps
              .whereType<Map<String, dynamic>>()
              .map(RuntimePropertySpec.fromJson)
              .toList()
        : const <RuntimePropertySpec>[];

    final layout = RuntimeNodeSpec.fromJson(rawLayout);
    final subtopics = <String>{};
    layout.collectSubtopics(subtopics);

    final isMultiTopic =
        json['multi_topic'] == true ||
        sendableTypes.isNotEmpty ||
        requiredSubtopics.isNotEmpty ||
        subtopics.isNotEmpty;

    return RuntimeWidgetSpec(
      name: name.trim(),
      aliases: aliases,
      isMultiTopic: isMultiTopic,
      matcher: WidgetMatcher(
        dataTypes: dataTypes,
        includeNumbers: includeNumbers,
        includeViewable: includeViewable,
        isArray: json['is_array'] is bool ? json['is_array'] as bool : null,
        structSchemas: structSchemas,
        sendableTypes: sendableTypes,
        displayGroup: json['display_group'] is String
            ? json['display_group'] as String
            : null,
        requiredSubtopics: requiredSubtopics,
        anyOfSubtopics: anyOfSubtopics,
      ),
      minWidth: json['min_width'] is num
          ? (json['min_width'] as num).toDouble()
          : null,
      minHeight: json['min_height'] is num
          ? (json['min_height'] as num).toDouble()
          : null,
      defaultWidth: json['default_width'] is num
          ? (json['default_width'] as num).toDouble()
          : null,
      defaultHeight: json['default_height'] is num
          ? (json['default_height'] as num).toDouble()
          : null,
      properties: properties,
      layout: layout,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    if (aliases.isNotEmpty) 'aliases': aliases.toList(),
    'multi_topic': isMultiTopic,
    if (minWidth != null) 'min_width': minWidth,
    if (minHeight != null) 'min_height': minHeight,
    if (defaultWidth != null) 'default_width': defaultWidth,
    if (defaultHeight != null) 'default_height': defaultHeight,
    if (properties.isNotEmpty)
      'properties': properties.map((p) => p.toJson()).toList(),
    'layout': layout.toJson(),
  };
}
