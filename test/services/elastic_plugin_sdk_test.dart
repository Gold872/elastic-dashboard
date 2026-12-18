import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:material_ui/material_ui.dart';

import 'package:elastic_dashboard/elastic_sdk.dart';
import 'package:elastic_dashboard/main.dart';
import 'package:elastic_dashboard/services/field_images.dart';
import 'package:elastic_dashboard/services/nt_connection.dart';
import 'package:elastic_dashboard/services/nt_widget_registry.dart';
import 'package:elastic_dashboard/widgets/draggable_containers/draggable_nt_widget_container.dart';
import 'package:elastic_dashboard/widgets/draggable_containers/models/nt_widget_container_model.dart';
import 'package:elastic_dashboard/widgets/network_tree/networktables_tree.dart';
import 'package:elastic_dashboard/widgets/network_tree/networktables_tree_row.dart';

import '../test_util.dart';

class FakeTelemetrySubscription extends ValueNotifier<Object?>
    implements TelemetrySubscription {
  @override
  final String topic;

  @override
  int timestamp = 0;

  final List<void Function(Object? value, int timestamp)> _listeners = [];

  FakeTelemetrySubscription(this.topic, [super.initialValue]);

  void emit(Object? nextValue, [int nextTimestamp = 100]) {
    timestamp = nextTimestamp;
    value = nextValue;
    for (final listener in _listeners) {
      listener(nextValue, nextTimestamp);
    }
  }

  @override
  void listen(void Function(Object? value, int timestamp) onChanged) {
    _listeners.add(onChanged);
    onChanged(value, timestamp);
  }

  @override
  Stream<Object?> periodicStream({bool yieldAll = true}) =>
      Stream<Object?>.value(value);

  @override
  Stream<({Object? value, DateTime timestamp})> timestampedStream({
    bool yieldAll = false,
  }) => Stream.value((
    value: value,
    timestamp: DateTime.fromMicrosecondsSinceEpoch(timestamp),
  ));
}

class FakeTelemetryClient implements TelemetryClient {
  final ValueNotifier<bool> _connected = ValueNotifier<bool>(true);
  final Map<String, FakeTelemetrySubscription> activeSubscriptions = {};
  final Map<String, NT4Topic> topics = {};
  final Map<String, Object?> publishedValues = {};
  int unsubscribeCalls = 0;

  @override
  ValueListenable<bool> get connected => _connected;

  @override
  bool get isConnected => _connected.value;

  @override
  int get serverTime => 1000000;

  @override
  TelemetrySubscription subscribe(String topic, [double period = 0.1]) =>
      activeSubscriptions.putIfAbsent(
        topic,
        () => FakeTelemetrySubscription(topic),
      );

  @override
  TelemetrySubscription subscribeAll(String topic, [double period = 0.1]) =>
      subscribe(topic, period);

  @override
  void unSubscribe(TelemetrySubscription subscription) {
    unsubscribeCalls++;
  }

  @override
  NT4Topic? getTopicFromName(String topic) => topics[topic];

  @override
  Object? getLastAnnouncedValue(String topic) => publishedValues[topic];

  @override
  void addTopicAnnounceListener(void Function(NT4Topic topic) onAnnounce) {}

  @override
  void removeTopicAnnounceListener(void Function(NT4Topic topic) onAnnounce) {}

  @override
  void addConnectedListener(VoidCallback callback) {}

  @override
  void removeConnectedListener(VoidCallback callback) {}

  @override
  void addDisconnectedListener(VoidCallback callback) {}

  @override
  void removeDisconnectedListener(VoidCallback callback) {}

  @override
  NT4Topic publishNewTopic(
    String name,
    NT4Type type, {
    Map<String, dynamic> properties = const {},
  }) {
    final topic = NT4Topic(name: name, type: type, properties: {...properties});
    topics[name] = topic;
    return topic;
  }

  @override
  void unpublishTopic(NT4Topic topic) {
    topics.remove(topic.name);
  }

  @override
  void updateDataFromSubscription(
    TelemetrySubscription subscription,
    dynamic data, [
    int? timestamp,
  ]) {
    publishedValues[subscription.topic] = data;
  }

  @override
  void updateDataFromTopic(NT4Topic topic, dynamic data, [int? timestamp]) {
    publishedValues[topic.name] = data;
  }
}

final class CustomRpmBadgeModel extends SingleTopicElasticWidgetModel {
  static const String widgetType = 'Custom RPM Badge';

  String unit;

  CustomRpmBadgeModel({
    required super.telemetry,
    required super.topic,
    super.config,
    super.period,
    super.dataType,
    this.unit = 'RPM',
  });

  CustomRpmBadgeModel.fromJson({
    required super.telemetry,
    required super.jsonData,
    super.config,
  }) : unit = jsonData['unit'] is String ? jsonData['unit'] as String : 'RPM',
       super.fromJson();

  @override
  String get type => widgetType;

  @override
  Map<String, dynamic> toPropertiesJson() => {
    ...super.toPropertiesJson(),
    'unit': unit,
  };

  @override
  List<Widget> buildEditProperties(BuildContext context) => [
    DialogTextInput(
      label: 'Unit Label',
      initialText: unit,
      onSubmit: (value) {
        unit = value;
        refresh();
      },
    ),
  ];
}

class CustomRpmBadgeWidget extends ElasticWidget {
  const CustomRpmBadgeWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final model = watchModel<CustomRpmBadgeModel>(context);
    return ValueListenableBuilder<Object?>(
      valueListenable: model.subscription!,
      builder: (context, value, _) =>
          Center(child: Text('${value ?? 0} ${model.unit}')),
    );
  }
}

final class CustomArmSubsystemModel extends MultiTopicElasticWidgetModel {
  static const String widgetType = 'Custom Arm Subsystem';

  late TelemetrySubscription angleSub;
  late TelemetrySubscription targetSub;

  CustomArmSubsystemModel({
    required super.telemetry,
    required super.topic,
    super.config,
    super.period,
  });

  CustomArmSubsystemModel.fromJson({
    required super.telemetry,
    required super.jsonData,
    super.config,
  }) : super.fromJson();

  @override
  String get type => widgetType;

  @override
  List<TelemetrySubscription> get subscriptions => [angleSub, targetSub];

  @override
  void initializeSubscriptions() {
    angleSub = telemetry.subscribe('$topic/angle', period);
    targetSub = telemetry.subscribe('$topic/target', period);
  }
}

class CustomArmSubsystemWidget extends ElasticWidget {
  const CustomArmSubsystemWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final model = watchModel<CustomArmSubsystemModel>(context);
    return Text('Arm:${model.topic}');
  }
}

class TestRoboticsPlugin implements ElasticPlugin {
  int registerCount = 0;

  @override
  String get id => 'org.team9999.robotics_plugin';

  @override
  String get name => 'Team 9999 Robotics Widgets';

  @override
  void onRegister() {
    registerCount++;
  }

  @override
  List<ElasticWidgetRegistration> get widgets => [
    ElasticWidgetRegistration<CustomRpmBadgeModel, CustomRpmBadgeWidget>(
      name: CustomRpmBadgeModel.widgetType,
      aliases: const {'RPM Badge'},
      createModel:
          ({
            required telemetry,
            required config,
            required topic,
            dataType,
            period,
          }) => CustomRpmBadgeModel(
            telemetry: telemetry,
            config: config,
            topic: topic,
            dataType: dataType,
            period: period,
          ),
      fromJson: ({required telemetry, required config, required jsonData}) =>
          CustomRpmBadgeModel.fromJson(
            telemetry: telemetry,
            config: config,
            jsonData: jsonData,
          ),
      buildWidget: CustomRpmBadgeWidget.new,
      matcher: WidgetMatcher(
        includeNumbers: true,
        structSchemas: const {'FlywheelState'},
      ),
      minWidth: 128,
      minHeight: 128,
    ),
    ElasticWidgetRegistration<
      CustomArmSubsystemModel,
      CustomArmSubsystemWidget
    >(
      name: CustomArmSubsystemModel.widgetType,
      isMultiTopic: true,
      createModel:
          ({
            required telemetry,
            required config,
            required topic,
            dataType,
            period,
          }) => CustomArmSubsystemModel(
            telemetry: telemetry,
            config: config,
            topic: topic,
            period: period,
          ),
      fromJson: ({required telemetry, required config, required jsonData}) =>
          CustomArmSubsystemModel.fromJson(
            telemetry: telemetry,
            config: config,
            jsonData: jsonData,
          ),
      buildWidget: CustomArmSubsystemWidget.new,
      matcher: const WidgetMatcher(
        sendableTypes: {'ArmSubsystem'},
        displayGroup: 'String Chooser',
        requiredSubtopics: ['angle', 'target'],
        anyOfSubtopics: ['calibrated', 'homed'],
      ),
      defaultWidth: 2,
      defaultHeight: 2,
    ),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NTWidgetRegistry.resetExternalRegistrations();
  });

  tearDown(NTWidgetRegistry.resetExternalRegistrations);

  test(
    'SDK models and WidgetMatcher work standalone against FakeTelemetryClient',
    () async {
      final fakeClient = FakeTelemetryClient();
      final model = CustomRpmBadgeModel(
        telemetry: fakeClient,
        topic: '/Shooter/RPM',
        dataType: NT4Type.double(),
        unit: 'rad/s',
      );

      expect(model.subscription, isNotNull);
      expect(await model.subscription!.periodicStream().first, isNull);
      expect(
        (await model.subscription!.timestampedStream().first).value,
        isNull,
      );

      final sub = fakeClient.activeSubscriptions['/Shooter/RPM']!;
      Object? observed;
      sub.listen((val, _) => observed = val);
      sub.emit(4200.0, 999);
      expect(observed, 4200.0);

      model.period = 0.02;
      model.resetSubscription();
      expect(fakeClient.unsubscribeCalls, 1);

      final json = model.toJson();
      expect(json['topic'], '/Shooter/RPM');
      expect(json['unit'], 'rad/s');
      expect(json['data_type'], 'double');

      final restored = CustomRpmBadgeModel.fromJson(
        telemetry: fakeClient,
        jsonData: json,
      );
      expect(restored.unit, 'rad/s');
      expect(restored.period, 0.02);

      final multi = CustomArmSubsystemModel(
        telemetry: fakeClient,
        topic: '/Arm',
      );
      expect(multi.subscriptions.length, 2);
      multi.resetSubscription();
      expect(fakeClient.unsubscribeCalls, 3);
      multi.softDispose(deleting: true);

      // Custom predicate and array filtering on WidgetMatcher
      final arrayOnly = WidgetMatcher(
        dataTypes: const {NT4DataType.float64},
        isArray: true,
      );
      expect(arrayOnly.matchesSingleTopic(NT4Type.double()), isFalse);
      expect(
        arrayOnly.matchesSingleTopic(NT4Type.array(NT4Type.double())),
        isTrue,
      );

      final predicateMatcher = WidgetMatcher(
        customTypePredicate: (type) => type.name == 'CustomProto',
      );
      expect(
        predicateMatcher.matchesSingleTopic(NT4Type.unknown('CustomProto')),
        isTrue,
      );
      expect(predicateMatcher.matchesSingleTopic(NT4Type.int()), isFalse);

      final publishedTopic = fakeClient.publishNewTopic(
        '/Shooter/Setpoint',
        NT4Type.double(),
        properties: const {'retained': true, 'persistent': true},
      );
      expect(publishedTopic.toPublishJson()['name'], '/Shooter/Setpoint');
      expect(publishedTopic.toUnpublishJson()['name'], '/Shooter/Setpoint');
      expect(publishedTopic.toPropertiesJson()['name'], '/Shooter/Setpoint');
      expect(publishedTopic.getTypeId(), NT4Type.double().typeId);
      expect(publishedTopic.isRetained, isTrue);
      expect(publishedTopic.isPersistent, isTrue);
      expect(publishedTopic.toString(), contains('/Shooter/Setpoint'));
      fakeClient.unpublishTopic(publishedTopic);
    },
  );

  testWidgets('ElasticModelScope throws clear FlutterError if missing', (
    widgetTester,
  ) async {
    await widgetTester.pumpWidget(
      const MaterialApp(home: CustomRpmBadgeWidget()),
    );
    expect(widgetTester.takeException(), isA<FlutterError>());
  });

  testWidgets(
    'Compile-time ElasticPlugin integrates with registry, tree, UI, and #215',
    (widgetTester) async {
      final prevOnError = FlutterError.onError;
      addTearDown(() => FlutterError.onError = prevOnError);
      FlutterError.onError = ignoreOverflowErrors;
      await FieldImages.loadFields('assets/fields/');
      final preferences = await SharedPreferences.getInstance();
      final NTConnection ntConnection = createMockOfflineNT4();
      final plugin = TestRoboticsPlugin();

      await widgetTester.pumpWidget(
        Elastic(
          ntConnection: ntConnection,
          preferences: preferences,
          version: '0.0.0.0',
          plugins: [plugin],
        ),
      );
      await widgetTester.pumpAndSettle();

      expect(plugin.registerCount, 1);
      expect(
        NTWidgetRegistry.isRegistered(CustomRpmBadgeModel.widgetType),
        isTrue,
      );
      expect(NTWidgetRegistry.isRegistered('RPM Badge'), isTrue);
      expect(NTWidgetRegistry.isRegistered('ArmSubsystem'), isTrue);

      // Single-topic display type discovery includes plugin for numeric & struct topics
      final numberTypes =
          NTWidgetRegistry.getAvailableDisplayTypesForSingleTopic(
            dataType: NT4Type.double(),
            currentType: 'Number Bar',
          );
      expect(numberTypes, contains(CustomRpmBadgeModel.widgetType));
      expect(
        numberTypes.indexOf(CustomRpmBadgeModel.widgetType),
        lessThan(numberTypes.indexOf('Text Display')),
      );

      // Multi-topic display group includes plugin
      final chooserTypes =
          NTWidgetRegistry.getAvailableDisplayTypesForMultiTopic(
            'ComboBox Chooser',
          );
      expect(chooserTypes, contains(CustomArmSubsystemModel.widgetType));

      // NetworkTableTreeRow discovers custom struct single-topic plugin
      final structRow = NetworkTableTreeRow(
        ntConnection: ntConnection,
        preferences: preferences,
        topic: '/Shooter/State',
        rowName: 'State',
        entry: TreeTopicEntry(
          topic: NT4Topic(
            name: '/Shooter/State',
            type: NT4Type.struct('FlywheelState'),
            properties: {},
          ),
        ),
      );
      final matchedStructModel = await structRow.getPrimaryWidget();
      expect(matchedStructModel?.type, CustomRpmBadgeModel.widgetType);

      // NetworkTableTreeRow discovers untyped subtable multi-topic plugin
      final armTableRow = NetworkTableTreeRow(
        ntConnection: ntConnection,
        preferences: preferences,
        topic: '/Mechanisms/Arm',
        rowName: 'Arm',
      );
      armTableRow.createNewRow(topic: '/Mechanisms/Arm/angle', name: 'angle');
      armTableRow.createNewRow(topic: '/Mechanisms/Arm/target', name: 'target');
      armTableRow.createNewRow(topic: '/Mechanisms/Arm/homed', name: 'homed');
      final matchedTableModel = await armTableRow.getPrimaryWidget();
      expect(matchedTableModel?.type, CustomArmSubsystemModel.widgetType);

      // Render plugin inside DraggableNTWidgetContainer and edit properties
      final rpmModel = NTWidgetRegistry.buildNTModelFromType(
        ntConnection,
        preferences,
        null,
        CustomRpmBadgeModel.widgetType,
        '/Shooter/RPM',
        dataType: NT4Type.double(),
      );
      final container = NTWidgetContainerModel(
        ntConnection: ntConnection,
        preferences: preferences,
        initialPosition: const Rect.fromLTWH(0, 0, 128, 128),
        title: 'Shooter RPM',
        childModel: rpmModel,
      );

      final key = GlobalKey();
      await widgetTester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<NTWidgetContainerModel>.value(
              key: key,
              value: container,
              child: const DraggableNTWidgetContainer(),
            ),
          ),
        ),
      );
      await widgetTester.pumpAndSettle();
      expect(find.text('0 RPM'), findsOneWidget);

      container.showEditProperties(key.currentContext!);
      await widgetTester.pumpAndSettle();

      final unitInput = find.widgetWithText(DialogTextInput, 'Unit Label');
      expect(unitInput, findsOneWidget);
      await widgetTester.enterText(unitInput, 'Hz');
      await widgetTester.testTextInput.receiveAction(TextInputAction.done);
      await widgetTester.pumpAndSettle();
      expect(find.text('0 Hz'), findsOneWidget);

      // Update topic/period & round-trip JSON
      rpmModel.topic = '/Shooter/MainRPM';
      rpmModel.period = 0.05;
      rpmModel.resetSubscription();
      final savedJson = container.toJson();
      final reloaded = NTWidgetContainerModel.fromJson(
        ntConnection: ntConnection,
        preferences: preferences,
        jsonData: savedJson,
      );
      expect(reloaded.childModel.type, CustomRpmBadgeModel.widgetType);
      expect(reloaded.childModel.topic, '/Shooter/MainRPM');
      expect(reloaded.childModel.toJson()['unit'], 'Hz');
      expect(
        reloaded.childModel.getAvailableDisplayTypes(),
        contains(CustomRpmBadgeModel.widgetType),
      );
      expect(reloaded.childModel.toPropertiesJson()['unit'], 'Hz');
      reloaded.childModel.init();

      final armReloaded = NTWidgetRegistry.buildNTModelFromJson(
        ntConnection,
        preferences,
        CustomArmSubsystemModel.widgetType,
        {'topic': '/Arm', 'period': 0.1},
      );
      expect(
        armReloaded.getAvailableDisplayTypes(),
        contains(CustomArmSubsystemModel.widgetType),
      );
      armReloaded.unSubscribe();
      armReloaded.dispose();

      container.softDispose(deleting: true);
      container.unSubscribe();
      container.dispose();

      // Unregister cleans up canonical name and aliases
      NTWidgetRegistry.unregister(CustomRpmBadgeModel.widgetType);
      expect(
        NTWidgetRegistry.isRegistered(CustomRpmBadgeModel.widgetType),
        isFalse,
      );
      expect(NTWidgetRegistry.isRegistered('RPM Badge'), isFalse);
    },
  );
}
