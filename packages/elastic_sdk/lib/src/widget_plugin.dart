import 'package:flutter/widgets.dart';

import 'nt4_type.dart';
import 'telemetry.dart';

/// Scoped, read-only dashboard configuration context passed to SDK widgets
/// in place of raw `SharedPreferences`.
class WidgetConfigContext {
  final double defaultPeriod;
  final double defaultGraphPeriod;
  final int gridSize;
  final double cornerRadius;

  const WidgetConfigContext({
    this.defaultPeriod = 0.06,
    this.defaultGraphPeriod = 0.033,
    this.gridSize = 128,
    this.cornerRadius = 15.0,
  });
}

/// Declarative compatibility matcher used by Elastic's widget registry to
/// discover compatible widgets for single topics, Sendables, and subtables.
class WidgetMatcher {
  final Set<NT4DataType> dataTypes;
  final bool includeNumbers;
  final bool includeViewable;
  final bool? isArray;
  final Set<String> structSchemas;
  final Set<String> sendableTypes;
  final String? displayGroup;
  final List<String> requiredSubtopics;
  final List<String> anyOfSubtopics;
  final bool Function(NT4Type type)? customTypePredicate;

  const WidgetMatcher({
    this.dataTypes = const {},
    this.includeNumbers = false,
    this.includeViewable = false,
    this.isArray,
    this.structSchemas = const {},
    this.sendableTypes = const {},
    this.displayGroup,
    this.requiredSubtopics = const [],
    this.anyOfSubtopics = const [],
    this.customTypePredicate,
  });

  bool get isGenericViewableFallback =>
      includeViewable &&
      dataTypes.isEmpty &&
      !includeNumbers &&
      structSchemas.isEmpty &&
      customTypePredicate == null;

  bool matchesSingleTopic(NT4Type type) {
    if (isArray != null && type.isArray != isArray) {
      return false;
    }

    if (customTypePredicate != null) {
      return customTypePredicate!(type);
    }

    if (dataTypes.contains(type.dataType)) {
      return true;
    }

    if (includeNumbers && type.dataType.isNumber) {
      return true;
    }

    if (type.isStruct && structSchemas.contains(type.name)) {
      return true;
    }

    if (includeViewable && type.isViewable) {
      return true;
    }

    return false;
  }

  bool matchesUntypedTable(bool Function(String rowName) hasRow) {
    if (requiredSubtopics.isEmpty && anyOfSubtopics.isEmpty) {
      return false;
    }

    for (final requiredRow in requiredSubtopics) {
      if (!hasRow(requiredRow)) {
        return false;
      }
    }

    if (anyOfSubtopics.isNotEmpty && !anyOfSubtopics.any(hasRow)) {
      return false;
    }

    return true;
  }
}

/// Unsealed base model for external compile-time Elastic widgets.
abstract base class ElasticWidgetModel extends ChangeNotifier {
  final TelemetryClient telemetry;
  final WidgetConfigContext config;

  String topic;
  late double period;

  ElasticWidgetModel({
    required this.telemetry,
    required this.topic,
    this.config = const WidgetConfigContext(),
    double? period,
  }) : period = period ?? config.defaultPeriod;

  ElasticWidgetModel.fromJson({
    required this.telemetry,
    required Map<String, dynamic> jsonData,
    this.config = const WidgetConfigContext(),
  }) : topic = jsonData['topic'] is String ? jsonData['topic'] as String : '',
       period = jsonData['period'] is num
           ? (jsonData['period'] as num).toDouble()
           : config.defaultPeriod;

  String get type;

  void init();

  void unSubscribe();

  void resetSubscription();

  void softDispose({bool deleting = false}) {}

  /// Reusable visual/behavioral settings eligible for per-widget defaults (#215).
  Map<String, dynamic> toPropertiesJson() => {'period': period};

  @mustCallSuper
  Map<String, dynamic> toJson() => {
    'topic': topic,
    ...toPropertiesJson(),
  };

  List<Widget> buildEditProperties(BuildContext context) => const [];

  void refresh() => notifyListeners();
}

/// Convenience base class for single-topic SDK widgets.
abstract base class SingleTopicElasticWidgetModel extends ElasticWidgetModel {
  NT4Type? dataType;
  TelemetrySubscription? subscription;

  SingleTopicElasticWidgetModel({
    required super.telemetry,
    required super.topic,
    super.config,
    super.period,
    this.dataType,
  }) {
    init();
  }

  SingleTopicElasticWidgetModel.fromJson({
    required super.telemetry,
    required super.jsonData,
    super.config,
  }) : dataType = NT4Type.parseNullable(
         jsonData['data_type'] is String
             ? jsonData['data_type'] as String
             : null,
       ),
       super.fromJson() {
    init();
  }

  @override
  @mustCallSuper
  void init() {
    subscription = telemetry.subscribe(topic, period);
  }

  @override
  void unSubscribe() {
    if (subscription != null) {
      telemetry.unSubscribe(subscription!);
    }
    refresh();
  }

  @override
  void resetSubscription() {
    if (subscription != null) {
      telemetry.unSubscribe(subscription!);
    }
    subscription = telemetry.subscribe(topic, period);
    refresh();
  }

  @override
  Map<String, dynamic> toJson() => {
    ...super.toJson(),
    if (dataType != null) 'data_type': dataType!.serialize(),
  };
}

/// Convenience base class for multi-topic SDK widgets.
abstract base class MultiTopicElasticWidgetModel extends ElasticWidgetModel {
  MultiTopicElasticWidgetModel({
    required super.telemetry,
    required super.topic,
    super.config,
    super.period,
  }) {
    init();
  }

  MultiTopicElasticWidgetModel.fromJson({
    required super.telemetry,
    required super.jsonData,
    super.config,
  }) : super.fromJson() {
    init();
  }

  List<TelemetrySubscription> get subscriptions => const [];

  void initializeSubscriptions() {}

  @override
  @mustCallSuper
  void init() {
    initializeSubscriptions();
  }

  @override
  void unSubscribe() {
    for (final sub in subscriptions) {
      telemetry.unSubscribe(sub);
    }
  }

  @override
  void resetSubscription() {
    unSubscribe();
    initializeSubscriptions();
    refresh();
  }
}

/// Internal `InheritedNotifier` scope allowing `ElasticWidget` subclasses to
/// watch their `ElasticWidgetModel` without requiring `package:provider`.
class ElasticModelScope extends InheritedNotifier<ElasticWidgetModel> {
  const ElasticModelScope({
    super.key,
    required ElasticWidgetModel model,
    required super.child,
  }) : super(notifier: model);

  static T watch<T extends ElasticWidgetModel>(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<ElasticModelScope>();
    if (scope == null || scope.notifier is! T) {
      throw FlutterError(
        'ElasticModelScope<$T> not found in widget tree.',
      );
    }
    return scope.notifier! as T;
  }
}

/// Base UI widget for external Elastic plugins.
abstract class ElasticWidget extends StatelessWidget {
  const ElasticWidget({super.key});

  T watchModel<T extends ElasticWidgetModel>(BuildContext context) =>
      ElasticModelScope.watch<T>(context);
}

typedef ElasticModelFactory<M extends ElasticWidgetModel> = M Function({
  required TelemetryClient telemetry,
  required WidgetConfigContext config,
  required String topic,
  NT4Type? dataType,
  double? period,
});

typedef ElasticModelJsonFactory<M extends ElasticWidgetModel> = M Function({
  required TelemetryClient telemetry,
  required WidgetConfigContext config,
  required Map<String, dynamic> jsonData,
});

typedef ElasticWidgetFactory<W extends ElasticWidget> = W Function({Key? key});

/// Co-located registration descriptor for an SDK widget.
class ElasticWidgetRegistration<
  M extends ElasticWidgetModel,
  W extends ElasticWidget
> {
  final String name;
  final Set<String> aliases;
  final ElasticModelFactory<M> createModel;
  final ElasticModelJsonFactory<M> fromJson;
  final ElasticWidgetFactory<W> buildWidget;
  final WidgetMatcher matcher;
  final bool isMultiTopic;
  final double? minWidth;
  final double? minHeight;
  final double? defaultWidth;
  final double? defaultHeight;

  const ElasticWidgetRegistration({
    required this.name,
    this.aliases = const {},
    required this.createModel,
    required this.fromJson,
    required this.buildWidget,
    this.matcher = const WidgetMatcher(),
    this.isMultiTopic = false,
    this.minWidth,
    this.minHeight,
    this.defaultWidth,
    this.defaultHeight,
  });
}

/// Top-level compile-time plugin bundle passed to `Elastic(plugins: [...])`
/// or `NTWidgetRegistry.registerPlugin(...)`.
abstract interface class ElasticPlugin {
  String get id;
  String get name;
  List<ElasticWidgetRegistration> get widgets;

  void onRegister() {}
}
