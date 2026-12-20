import 'package:dot_cast/dot_cast.dart';
import 'package:elastic_sdk/elastic_sdk.dart';
import 'package:provider/provider.dart';

import 'package:material_ui/material_ui.dart';

import 'package:elastic_dashboard/services/nt4_client.dart';
import 'package:elastic_dashboard/services/text_formatter_builder.dart';
import 'package:elastic_dashboard/widgets/dialog_widgets/dialog_color_picker.dart';
import 'package:elastic_dashboard/widgets/dialog_widgets/dialog_dropdown_chooser.dart';
import 'package:elastic_dashboard/widgets/dialog_widgets/dialog_text_input.dart';
import 'package:elastic_dashboard/widgets/dialog_widgets/dialog_toggle_switch.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/nt_widget.dart';

mixin RuntimeDeclarativePropertiesMixin on NTWidgetModel {
  RuntimeWidgetSpec get spec;

  final Map<String, Object?> propertyValues = {};

  void initRuntimeProperties([Map<String, dynamic>? jsonData]) {
    for (final prop in spec.properties) {
      final raw = jsonData != null && jsonData.containsKey(prop.key)
          ? jsonData[prop.key]
          : prop.defaultValue;
      propertyValues[prop.key] = _coercePropertyValue(prop, raw);
    }
  }

  Object? _coercePropertyValue(RuntimePropertySpec prop, Object? raw) =>
      switch (prop.type) {
        RuntimePropertyType.color =>
          parseRuntimeColor(raw)?.toARGB32() ?? Colors.blueAccent.toARGB32(),
        RuntimePropertyType.boolean =>
          raw is bool ? raw : (raw?.toString().toLowerCase() == 'true'),
        RuntimePropertyType.number =>
          raw is num
              ? raw.toDouble()
              : (double.tryParse(raw?.toString() ?? '') ?? 0.0),
        RuntimePropertyType.choice =>
          raw is String && (prop.choices.isEmpty || prop.choices.contains(raw))
              ? raw
              : (prop.choices.isNotEmpty ? prop.choices.first : ''),
        RuntimePropertyType.text => raw?.toString() ?? '',
      };

  Map<String, dynamic> runtimePropertiesToJson() => {
    for (final prop in spec.properties)
      if (propertyValues.containsKey(prop.key))
        prop.key: propertyValues[prop.key],
  };

  Object? resolveLiveValue([String? subtopic]);

  void executeRuntimeAction(RuntimeActionSpec action);

  List<Widget> buildRuntimePropertyEditors() => [
    for (final prop in spec.properties) ...[
      _buildSingleEditor(prop),
      const SizedBox(height: 5),
    ],
  ];

  Widget _buildSingleEditor(RuntimePropertySpec prop) {
    final current = propertyValues[prop.key];
    return switch (prop.type) {
      RuntimePropertyType.color => DialogColorPicker(
        label: prop.label,
        initialColor: Color(
          current is int ? current : Colors.blueAccent.toARGB32(),
        ),
        defaultColor: parseRuntimeColor(prop.defaultValue),
        onColorPicked: (color) {
          propertyValues[prop.key] = color.toARGB32();
          refresh();
        },
      ),
      RuntimePropertyType.choice => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(prop.label),
          DialogDropdownChooser<String>(
            choices: prop.choices,
            initialValue: current is String ? current : null,
            onSelectionChanged: (value) {
              if (value == null) {
                return;
              }
              propertyValues[prop.key] = value;
              refresh();
            },
          ),
        ],
      ),
      RuntimePropertyType.number => DialogTextInput(
        label: prop.label,
        initialText: (current ?? 0.0).toString(),
        formatter: TextFormatterBuilder.decimalTextFormatter(
          allowNegative: true,
        ),
        onSubmit: (value) {
          final parsed = double.tryParse(value);
          if (parsed == null) {
            return;
          }
          propertyValues[prop.key] = parsed;
          refresh();
        },
      ),
      RuntimePropertyType.boolean => DialogToggleSwitch(
        label: prop.label,
        initialValue: current == true,
        onToggle: (value) {
          propertyValues[prop.key] = value;
          refresh();
        },
      ),
      RuntimePropertyType.text => DialogTextInput(
        label: prop.label,
        initialText: current?.toString() ?? '',
        allowEmptySubmission: true,
        onSubmit: (value) {
          propertyValues[prop.key] = value;
          refresh();
        },
      ),
    };
  }
}

Color? parseRuntimeColor(Object? raw, [Map<String, Object?>? properties]) {
  if (raw == null) {
    return null;
  }
  if (raw is int) {
    return Color(raw);
  }
  if (raw is String) {
    if (properties != null && raw.startsWith('{{prop.') && raw.endsWith('}}')) {
      final key = raw.substring('{{prop.'.length, raw.length - 2).trim();
      return parseRuntimeColor(properties[key]);
    }
    final normalized = raw.trim().toLowerCase();
    switch (normalized) {
      case 'green':
        return Colors.green;
      case 'red':
        return Colors.red;
      case 'blue':
        return Colors.blue;
      case 'orange':
        return Colors.orange;
      case 'yellow':
        return Colors.yellow;
      case 'white':
        return Colors.white;
      case 'black':
        return Colors.black;
      case 'grey':
      case 'gray':
        return Colors.grey;
    }
    String hex = raw.trim().toUpperCase().replaceAll('#', '');
    if (hex.length == 6) {
      hex = 'FF$hex';
    }
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed != null) {
      return Color(parsed);
    }
  }
  return null;
}

class RuntimeSingleTopicWidgetModel extends SingleTopicNTWidgetModel
    with RuntimeDeclarativePropertiesMixin {
  @override
  final RuntimeWidgetSpec spec;

  NT4Topic? _publishedTopic;

  @override
  String get type => spec.name;

  RuntimeSingleTopicWidgetModel({
    required this.spec,
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.ntStructMeta,
    super.dataType,
    super.period,
  }) {
    initRuntimeProperties();
  }

  RuntimeSingleTopicWidgetModel.fromJson({
    required this.spec,
    required super.ntConnection,
    required super.preferences,
    required Map<String, dynamic> jsonData,
  }) : super.fromJson(jsonData: jsonData) {
    initRuntimeProperties(jsonData);
  }

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    ...runtimePropertiesToJson(),
  };

  @override
  List<Widget> getEditProperties(BuildContext context) =>
      buildRuntimePropertyEditors();

  @override
  Object? resolveLiveValue([String? subtopic]) => subscription?.value;

  @override
  void executeRuntimeAction(RuntimeActionSpec action) {
    final Object? nextValue = switch (action.type) {
      RuntimeActionType.publishValue => action.value,
      RuntimeActionType.toggleBoolean =>
        !(tryCast<bool>(subscription?.value) ?? false),
    };
    if (nextValue == null) {
      return;
    }
    _publishToTopic(topic, nextValue);
  }

  void _publishToTopic(String targetTopic, Object value) {
    createTopicIfNull();
    final inferredType = switch (value) {
      bool() => NT4Type.boolean(),
      int() => NT4Type.int(),
      double() => NT4Type.double(),
      _ => NT4Type.string(),
    };
    _publishedTopic ??=
        ntTopic ?? ntConnection.publishNewTopic(targetTopic, inferredType);
    if (!ntConnection.isTopicPublished(_publishedTopic)) {
      ntConnection.publishTopic(_publishedTopic!);
    }
    ntConnection.updateDataFromTopic(_publishedTopic!, value);
    subscription?.updateValue(value, subscription!.timestamp);
    refresh();
  }

  @override
  void softDispose({bool deleting = false}) {
    if (deleting &&
        _publishedTopic != null &&
        ntConnection.isTopicPublished(_publishedTopic)) {
      ntConnection.unpublishTopic(_publishedTopic!);
    }
  }
}

class RuntimeMultiTopicWidgetModel extends MultiTopicNTWidgetModel
    with RuntimeDeclarativePropertiesMixin {
  @override
  final RuntimeWidgetSpec spec;

  final Map<String, NT4Subscription> _subtopicMap = {};
  final Map<String, NT4Topic> _publishedTopics = {};

  @override
  String get type => spec.name;

  @override
  List<NT4Subscription> get subscriptions => _subtopicMap.values.toList();

  RuntimeMultiTopicWidgetModel({
    required this.spec,
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  }) {
    initRuntimeProperties();
  }

  RuntimeMultiTopicWidgetModel.fromJson({
    required this.spec,
    required super.ntConnection,
    required super.preferences,
    required Map<String, dynamic> jsonData,
  }) : super.fromJson(jsonData: jsonData) {
    initRuntimeProperties(jsonData);
  }

  @override
  void initializeSubscriptions() {
    _subtopicMap.clear();
    for (final sub in spec.referencedSubtopics) {
      final fullTopic = sub.startsWith('/') ? sub : '$topic/$sub';
      final ntSub = ntConnection.subscribe(fullTopic, period);
      ntSub.addListener(refresh);
      _subtopicMap[sub] = ntSub;
    }
  }

  @override
  void unSubscribe() {
    for (final sub in _subtopicMap.values) {
      sub.removeListener(refresh);
      ntConnection.unSubscribe(sub);
    }
  }

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    ...runtimePropertiesToJson(),
  };

  @override
  List<Widget> getEditProperties(BuildContext context) =>
      buildRuntimePropertyEditors();

  @override
  Object? resolveLiveValue([String? subtopic]) =>
      subtopic != null ? _subtopicMap[subtopic]?.value : null;

  @override
  void executeRuntimeAction(RuntimeActionSpec action) {
    final sub = action.subtopic;
    final targetTopic = sub == null || sub.isEmpty
        ? topic
        : (sub.startsWith('/') ? sub : '$topic/$sub');
    final currentVal = sub != null ? _subtopicMap[sub]?.value : null;
    final Object? nextValue = switch (action.type) {
      RuntimeActionType.publishValue => action.value,
      RuntimeActionType.toggleBoolean => !(tryCast<bool>(currentVal) ?? false),
    };
    if (nextValue == null) {
      return;
    }
    final inferredType = switch (nextValue) {
      bool() => NT4Type.boolean(),
      int() => NT4Type.int(),
      double() => NT4Type.double(),
      _ => NT4Type.string(),
    };
    final pubTopic = _publishedTopics.putIfAbsent(
      targetTopic,
      () =>
          ntConnection.getTopicFromName(targetTopic) ??
          ntConnection.publishNewTopic(targetTopic, inferredType),
    );
    if (!ntConnection.isTopicPublished(pubTopic)) {
      ntConnection.publishTopic(pubTopic);
    }
    ntConnection.updateDataFromTopic(pubTopic, nextValue);
    if (sub != null && _subtopicMap.containsKey(sub)) {
      _subtopicMap[sub]!.updateValue(nextValue, _subtopicMap[sub]!.timestamp);
    }
    refresh();
  }

  @override
  void softDispose({bool deleting = false}) {
    if (deleting) {
      for (final pub in _publishedTopics.values) {
        if (ntConnection.isTopicPublished(pub)) {
          ntConnection.unpublishTopic(pub);
        }
      }
    }
  }
}

class RuntimeDeclarativeWidget extends NTWidget {
  const RuntimeDeclarativeWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.watch<NTWidgetModel>();
    if (model is! RuntimeDeclarativePropertiesMixin) {
      return const SizedBox.shrink();
    }

    if (model case SingleTopicNTWidgetModel(:final subscription?)) {
      return ValueListenableBuilder<Object?>(
        valueListenable: subscription,
        builder: (context, _, _) =>
            _buildNode(context, model, model.spec.layout),
      );
    }

    return _buildNode(context, model, model.spec.layout);
  }

  String _interpolate(
    String template,
    Object? liveValue,
    RuntimeDeclarativePropertiesMixin model,
  ) {
    String output = template.replaceAll('{{value}}', '${liveValue ?? ''}');
    output = output.replaceAll('{{topic}}', model.topic);
    for (final entry in model.propertyValues.entries) {
      output = output.replaceAll(
        '{{prop.${entry.key}}}',
        '${entry.value ?? ''}',
      );
    }
    return output;
  }

  ({Color? color, String? text}) _evaluateOverrides(
    RuntimeNodeSpec node,
    Object? liveValue,
    RuntimeDeclarativePropertiesMixin model,
  ) {
    Color? resolvedColor = parseRuntimeColor(node.color, model.propertyValues);
    String? resolvedText = node.text;

    for (final rule in node.rules) {
      if (rule.matches(liveValue)) {
        if (rule.color != null) {
          resolvedColor =
              parseRuntimeColor(rule.color, model.propertyValues) ??
              resolvedColor;
        }
        if (rule.text != null) {
          resolvedText = rule.text;
        }
      }
    }

    return (
      color: resolvedColor,
      text: resolvedText != null
          ? _interpolate(resolvedText, liveValue, model)
          : null,
    );
  }

  Widget _buildNode(
    BuildContext context,
    RuntimeDeclarativePropertiesMixin model,
    RuntimeNodeSpec node,
  ) {
    final liveValue = model.resolveLiveValue(node.subtopic);
    final overrides = _evaluateOverrides(node, liveValue, model);

    return switch (node.type) {
      RuntimeNodeType.box => Container(
        padding: EdgeInsets.all(node.padding ?? 8.0),
        decoration: BoxDecoration(
          color: overrides.color,
          borderRadius: BorderRadius.circular(node.borderRadius ?? 12.0),
        ),
        child: node.children.isEmpty
            ? (overrides.text != null
                  ? Center(
                      child: Text(
                        overrides.text!,
                        style: TextStyle(fontSize: node.fontSize),
                      ),
                    )
                  : const SizedBox.expand())
            : (node.children.length == 1
                  ? _buildNode(context, model, node.children.first)
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final child in node.children)
                          Flexible(child: _buildNode(context, model, child)),
                      ],
                    )),
      ),
      RuntimeNodeType.row => Padding(
        padding: EdgeInsets.all(node.padding ?? 4.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final child in node.children)
              Flexible(child: _buildNode(context, model, child)),
          ],
        ),
      ),
      RuntimeNodeType.column => Padding(
        padding: EdgeInsets.all(node.padding ?? 4.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (final child in node.children)
              Flexible(child: _buildNode(context, model, child)),
          ],
        ),
      ),
      RuntimeNodeType.text => Center(
        child: Text(
          overrides.text ?? '${liveValue ?? ''}',
          textAlign: TextAlign.center,
          style: TextStyle(color: overrides.color, fontSize: node.fontSize),
        ),
      ),
      RuntimeNodeType.progress => Center(
        child: Padding(
          padding: EdgeInsets.all(node.padding ?? 8.0),
          child: LinearProgressIndicator(
            value: _computeProgress(liveValue, node.min, node.max),
            color: overrides.color,
          ),
        ),
      ),
      RuntimeNodeType.button => Center(
        child: ElevatedButton(
          style: overrides.color != null
              ? ElevatedButton.styleFrom(backgroundColor: overrides.color)
              : null,
          onPressed: node.action != null
              ? () => model.executeRuntimeAction(node.action!)
              : null,
          child: Text(overrides.text ?? 'Action'),
        ),
      ),
      RuntimeNodeType.toggle => Center(
        child: Switch(
          value: liveValue == true,
          activeTrackColor: overrides.color,
          onChanged: (_) => model.executeRuntimeAction(
            node.action ??
                RuntimeActionSpec(
                  type: RuntimeActionType.toggleBoolean,
                  subtopic: node.subtopic,
                ),
          ),
        ),
      ),
    };
  }

  double _computeProgress(Object? liveValue, double min, double max) {
    final numeric = liveValue is num ? liveValue.toDouble() : min;
    final span = max - min;
    if (span <= 0) {
      return 0.0;
    }
    return ((numeric - min) / span).clamp(0.0, 1.0);
  }
}
