import 'package:dot_cast/dot_cast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:material_ui/material_ui.dart';

import 'package:elastic_dashboard/services/nt4_client.dart';
import 'package:elastic_dashboard/services/nt4_type.dart';
import 'package:elastic_dashboard/services/nt_connection.dart';
import 'package:elastic_dashboard/services/nt_widget_registry.dart';
import 'package:elastic_dashboard/services/settings.dart';
import 'package:elastic_dashboard/services/widget_defaults_store.dart';

abstract class NTWidgetModel extends ChangeNotifier {
  String get type;

  final NTConnection ntConnection;
  final SharedPreferences preferences;

  late double _period;

  late String _topic;

  // ignore: unnecessary_getters_setters
  String get topic => _topic;

  set topic(String value) => _topic = value;

  // ignore: unnecessary_getters_setters
  double get period => _period;

  set period(double value) => _period = value;

  NTWidgetModel({
    required this.ntConnection,
    required this.preferences,
    required this._topic,
    double? period,
  }) {
    this.period =
        period ??
        preferences.getDouble(PrefKeys.defaultPeriod) ??
        Defaults.defaultPeriod;
  }

  NTWidgetModel.fromJson({
    required this.ntConnection,
    required this.preferences,
    required Map<String, dynamic> jsonData,
  }) {
    _topic = tryCast(jsonData['topic']) ?? '';

    _period =
        tryCast(jsonData['period']) ??
        preferences.getDouble(PrefKeys.defaultPeriod) ??
        Defaults.defaultPeriod;
  }

  @mustCallSuper
  Map<String, dynamic> toJson() => {'topic': topic, 'period': period};

  /// Reusable settings map excluding instance-specific topic/type bindings (#215).
  Map<String, dynamic> toPropertiesJson() =>
      WidgetDefaultsStore.extractReusableProperties(toJson());

  void init();

  void unSubscribe();

  void softDispose({bool deleting = false});

  void resetSubscription();

  List<String> getAvailableDisplayTypes();

  List<Widget> getEditProperties(BuildContext context) => const [];

  void refresh() => notifyListeners();
}

class SingleTopicNTWidgetModel extends NTWidgetModel {
  String _typeOverride = 'NTWidget';
  @override
  String get type => _typeOverride;

  NT4Type? dataType;

  NT4Subscription? subscription;
  NT4StructMeta? ntStructMeta;
  NT4Topic? ntTopic;

  SingleTopicNTWidgetModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    this.ntStructMeta,
    this.dataType,
    super.period,
  }) : super() {
    init();
  }

  SingleTopicNTWidgetModel.createDefault({
    required super.ntConnection,
    required super.preferences,
    required String type,
    required super.topic,
    this.ntStructMeta,
    this.dataType,
    super.period,
  }) : _typeOverride = type,
       super() {
    init();
  }

  SingleTopicNTWidgetModel.createDefaultFromJson({
    required super.ntConnection,
    required super.preferences,
    required Map<String, dynamic> jsonData,
    required String type,
  }) : _typeOverride = type,
       super.fromJson(jsonData: jsonData) {
    dataType = NT4Type.parseNullable(tryCast(jsonData['data_type']));

    Map<String, dynamic>? structMetaJson = jsonData['struct_meta'];
    if (structMetaJson != null) {
      ntStructMeta = NT4StructMeta.fromJson(structMetaJson);
    }

    init();
  }

  SingleTopicNTWidgetModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required Map<String, dynamic> jsonData,
  }) : super.fromJson(jsonData: jsonData) {
    dataType = NT4Type.parseNullable(tryCast(jsonData['data_type']));

    Map<String, dynamic>? structMetaJson = jsonData['struct_meta'];
    if (structMetaJson != null) {
      ntStructMeta = NT4StructMeta.fromJson(structMetaJson);
    }

    init();
  }

  @override
  @mustCallSuper
  Map<String, dynamic> toJson() {
    if (dataType == null && ntConnection.isNT4Connected) {
      createTopicIfNull();
      dataType = ntStructMeta?.type ?? ntTopic?.type ?? dataType;
    }

    return {
      ...super.toJson(),
      'data_type': ?dataType?.serialize(),
      'struct_meta': ?ntStructMeta?.toJson(),
    };
  }

  @override
  List<String> getAvailableDisplayTypes() {
    createTopicIfNull();
    dataType = ntStructMeta?.type ?? ntTopic?.type ?? dataType;

    return NTWidgetRegistry.getAvailableDisplayTypesForSingleTopic(
      dataType: dataType,
      currentType: type,
    );
  }

  @override
  @mustCallSuper
  void init() async {
    subscription = ntConnection.subscribeWithOptions(
      topic,
      NT4SubscriptionOptions(
        periodicRateSeconds: period,
        structMeta: ntStructMeta,
      ),
    );
  }

  void createTopicIfNull() {
    ntTopic ??= ntConnection.getTopicFromName(topic);
  }

  @override
  void unSubscribe() {
    if (subscription != null) {
      ntConnection.unSubscribe(subscription!);
    }
    refresh();
  }

  @override
  void softDispose({bool deleting = false}) {}

  @override
  void resetSubscription() {
    if (subscription == null) {
      subscription = ntConnection.subscribeWithOptions(
        topic,
        NT4SubscriptionOptions(
          periodicRateSeconds: period,
          structMeta: ntStructMeta,
        ),
      );

      ntTopic = null;

      refresh();
      return;
    }

    bool resetDataType = subscription!.topic != topic;

    ntConnection.unSubscribe(subscription!);
    subscription = ntConnection.subscribeWithOptions(
      topic,
      NT4SubscriptionOptions(
        periodicRateSeconds: period,
        structMeta: ntStructMeta,
      ),
    );

    ntTopic = null;

    createTopicIfNull();
    if (resetDataType) {
      if (ntTopic == null && ntConnection.isNT4Connected) {
        dataType = null;
      } else {
        dataType = ntStructMeta?.type ?? ntTopic?.type ?? dataType;
      }
    }

    // If the path of the struct has changed, we want to update its
    // value of the struct field
    if (ntStructMeta != null) {
      subscription!.updateValue(
        ntConnection.getLastAnnouncedValue(topic),
        subscription!.timestamp,
      );
    }

    refresh();
  }
}

class MultiTopicNTWidgetModel extends NTWidgetModel {
  @override
  String get type => 'NTWidget';

  List<NT4Subscription> get subscriptions => [];

  MultiTopicNTWidgetModel({
    required super.ntConnection,
    required super.preferences,
    required super.topic,
    super.period,
  }) : super() {
    init();
  }

  MultiTopicNTWidgetModel.fromJson({
    required super.ntConnection,
    required super.preferences,
    required super.jsonData,
  }) : super.fromJson() {
    init();
  }

  @override
  @mustCallSuper
  void init() {
    initializeSubscriptions();
  }

  void initializeSubscriptions() {}

  @override
  void unSubscribe() {
    for (NT4Subscription subscription in subscriptions) {
      ntConnection.unSubscribe(subscription);
    }
  }

  @override
  void resetSubscription() {
    for (NT4Subscription subscription in subscriptions) {
      ntConnection.unSubscribe(subscription);
    }

    initializeSubscriptions();
    refresh();
  }

  @override
  List<String> getAvailableDisplayTypes() =>
      NTWidgetRegistry.getAvailableDisplayTypesForMultiTopic(type);

  @override
  void softDispose({bool deleting = false}) {}
}

abstract class NTWidget extends StatelessWidget {
  const NTWidget({super.key});
}
