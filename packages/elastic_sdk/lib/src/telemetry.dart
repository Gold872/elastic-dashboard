import 'package:flutter/foundation.dart';

import 'nt4_type.dart';

/// Represents an announced or client-published NT4 topic.
class NT4Topic {
  final String name;
  final NT4Type type;
  int id;
  int pubUID;
  final Map<String, dynamic> properties;

  NT4Topic({
    required this.name,
    required this.type,
    this.id = 0,
    this.pubUID = 0,
    required this.properties,
  });

  @override
  String toString() =>
      'NT4Topic(Name: $name, Type: $type, ID: $id, PubUID: $pubUID, Properties: $properties)';

  Map<String, dynamic> toPublishJson() => {
    'name': name,
    'type': type.serialize(),
    'pubuid': pubUID,
  };

  Map<String, dynamic> toUnpublishJson() => {'name': name, 'pubuid': pubUID};

  Map<String, dynamic> toPropertiesJson() => {
    'name': name,
    'update': properties,
  };

  int getTypeId() => type.typeId;

  bool get isRetained =>
      properties.containsKey('retained') && properties['retained'] == true;

  bool get isPersistent =>
      properties.containsKey('persistent') && properties['persistent'] == true;
}

/// Read-only struct field metadata exposed across the SDK boundary.
abstract interface class TelemetryStructMeta {
  List<String> get path;
  String get schemaName;
  NT4Type? get type;
  Map<String, dynamic> toJson();
}

/// Narrow subscription handle exposed to widgets and plugins.
abstract interface class TelemetrySubscription
    implements ValueListenable<Object?> {
  String get topic;
  int get timestamp;

  void listen(void Function(Object? value, int timestamp) onChanged);

  Stream<Object?> periodicStream({bool yieldAll = true});

  Stream<({Object? value, DateTime timestamp})> timestampedStream({
    bool yieldAll = false,
  });
}

/// Narrow telemetry client contract implemented directly by Elastic's
/// `NTConnection` with zero wrapper overhead.
abstract interface class TelemetryClient {
  ValueListenable<bool> get connected;
  bool get isConnected;
  int get serverTime;

  TelemetrySubscription subscribe(String topic, [double period = 0.1]);
  TelemetrySubscription subscribeAll(String topic, [double period = 0.1]);
  void unSubscribe(covariant TelemetrySubscription subscription);

  NT4Topic? getTopicFromName(String topic);
  Object? getLastAnnouncedValue(String topic);

  void addTopicAnnounceListener(void Function(NT4Topic topic) onAnnounce);
  void removeTopicAnnounceListener(void Function(NT4Topic topic) onAnnounce);

  void addConnectedListener(VoidCallback callback);
  void removeConnectedListener(VoidCallback callback);
  void addDisconnectedListener(VoidCallback callback);
  void removeDisconnectedListener(VoidCallback callback);

  NT4Topic publishNewTopic(
    String name,
    NT4Type type, {
    Map<String, dynamic> properties = const {},
  });
  void unpublishTopic(NT4Topic topic);

  void updateDataFromSubscription(
    covariant TelemetrySubscription subscription,
    dynamic data, [
    int? timestamp,
  ]);
  void updateDataFromTopic(NT4Topic topic, dynamic data, [int? timestamp]);
}
