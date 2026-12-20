import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:material_ui/material_ui.dart';

import 'package:elastic_dashboard/services/nt4_client.dart';
import 'package:elastic_dashboard/services/nt4_type.dart';
import 'package:elastic_dashboard/services/nt_connection.dart';
import 'package:elastic_dashboard/services/nt_widget_registry.dart';
import 'package:elastic_dashboard/services/widget_defaults_store.dart';
import 'package:elastic_dashboard/widgets/draggable_containers/draggable_nt_widget_container.dart';
import 'package:elastic_dashboard/widgets/draggable_containers/models/nt_widget_container_model.dart';
import 'package:elastic_dashboard/widgets/network_tree/networktables_tree.dart';
import 'package:elastic_dashboard/widgets/network_tree/networktables_tree_row.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/boolean_box.dart';
import 'package:elastic_dashboard/widgets/nt_widgets/single_topic/radial_gauge.dart';

import '../test_util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'WidgetDefaultsStore strips instance binding keys and handles corrupt data',
    () async {
      final preferences = await SharedPreferences.getInstance();

      expect(
        WidgetDefaultsStore.hasDefaults(preferences, BooleanBox.widgetType),
        isFalse,
      );
      expect(
        WidgetDefaultsStore.getDefaults(preferences, BooleanBox.widgetType),
        isNull,
      );

      await WidgetDefaultsStore.saveDefaults(
        preferences,
        BooleanBox.widgetType,
        {
          'topic': '/SmartDashboard/Test',
          'data_type': 'boolean',
          'struct_meta': {'schema_name': 'Pose2d', 'path': []},
          'period': 0.25,
          'true_color': Colors.blue.toARGB32(),
          'true_icon': 'Checkmark',
        },
      );

      expect(
        WidgetDefaultsStore.hasDefaults(preferences, BooleanBox.widgetType),
        isTrue,
      );

      final loaded = WidgetDefaultsStore.getDefaults(
        preferences,
        BooleanBox.widgetType,
      );
      expect(loaded, isNotNull);
      expect(loaded!.containsKey('topic'), isFalse);
      expect(loaded.containsKey('data_type'), isFalse);
      expect(loaded.containsKey('struct_meta'), isFalse);
      expect(loaded['period'], 0.25);
      expect(loaded['true_color'], Colors.blue.toARGB32());
      expect(loaded['true_icon'], 'Checkmark');

      await WidgetDefaultsStore.clearDefaults(
        preferences,
        BooleanBox.widgetType,
      );
      expect(
        WidgetDefaultsStore.hasDefaults(preferences, BooleanBox.widgetType),
        isFalse,
      );

      await preferences.setString(
        WidgetDefaultsStore.storageKey(BooleanBox.widgetType),
        '{not-valid-json',
      );
      expect(
        WidgetDefaultsStore.getDefaults(preferences, BooleanBox.widgetType),
        isNull,
      );

      await preferences.setString(
        WidgetDefaultsStore.storageKey(BooleanBox.widgetType),
        '[1, 2, 3]',
      );
      expect(
        WidgetDefaultsStore.getDefaults(preferences, BooleanBox.widgetType),
        isNull,
      );
    },
  );

  test(
    'Saved defaults automatically apply to newly created widgets and aliases',
    () async {
      final preferences = await SharedPreferences.getInstance();
      final NTConnection ntConnection = createMockOfflineNT4();

      await WidgetDefaultsStore.saveDefaults(
        preferences,
        BooleanBox.widgetType,
        {
          'period': 0.2,
          'true_color': Colors.cyan.toARGB32(),
          'false_color': Colors.amber.toARGB32(),
          'true_icon': 'Checkmark',
          'false_icon': 'X',
        },
      );

      final created = NTWidgetRegistry.buildNTModelFromType(
        ntConnection,
        preferences,
        null,
        BooleanBox.widgetType,
        '/SmartDashboard/ArmReady',
        dataType: NT4Type.boolean(),
      ) as BooleanBoxModel;

      expect(created.topic, '/SmartDashboard/ArmReady');
      expect(created.period, 0.2);
      expect(created.trueColor.toARGB32(), Colors.cyan.toARGB32());
      expect(created.falseColor.toARGB32(), Colors.amber.toARGB32());
      expect(created.trueIcon, 'Checkmark');
      expect(created.falseIcon, 'X');

      final treeEntry = TreeTopicEntry(
        topic: NT4Topic(
          name: '/SmartDashboard/ShooterReady',
          type: NT4Type.boolean(),
          properties: {},
        ),
      );
      final fromTree = NetworkTableTreeRow.getNTWidgetFromTopic(
        ntConnection,
        preferences,
        treeEntry,
      ) as BooleanBoxModel;
      expect(fromTree.trueColor.toARGB32(), Colors.cyan.toARGB32());
      expect(fromTree.trueIcon, 'Checkmark');

      await WidgetDefaultsStore.saveDefaults(
        preferences,
        RadialGaugeWidget.widgetType,
        {'min_value': -50.0, 'max_value': 250.0},
      );
      final viaAlias = NTWidgetRegistry.buildNTModelFromType(
        ntConnection,
        preferences,
        null,
        'Simple Dial',
        '/SmartDashboard/RPM',
        dataType: NT4Type.double(),
      ) as RadialGaugeModel;
      expect(viaAlias.minValue, -50.0);
      expect(viaAlias.maxValue, 250.0);
    },
  );

  testWidgets(
    'Edit Properties Set as Default and Reset to Default buttons (#215)',
    (widgetTester) async {
      final prevOnError = FlutterError.onError;
      addTearDown(() => FlutterError.onError = prevOnError);
      FlutterError.onError = ignoreOverflowErrors;
      final preferences = await SharedPreferences.getInstance();
      final NTConnection ntConnection = createMockOfflineNT4();

      final initialModel = BooleanBoxModel(
        ntConnection: ntConnection,
        preferences: preferences,
        topic: '/SmartDashboard/Intake',
        dataType: NT4Type.boolean(),
      );

      final containerModel = NTWidgetContainerModel(
        ntConnection: ntConnection,
        preferences: preferences,
        initialPosition: const Rect.fromLTWH(0, 0, 128, 128),
        title: 'Intake',
        childModel: initialModel,
      );

      final key = GlobalKey();
      await widgetTester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<NTWidgetContainerModel>.value(
              key: key,
              value: containerModel,
              child: const DraggableNTWidgetContainer(),
            ),
          ),
        ),
      );
      await widgetTester.pumpAndSettle();

      initialModel.trueColor = Colors.purple;
      initialModel.trueIcon = 'Checkmark';

      containerModel.showEditProperties(key.currentContext!);
      await widgetTester.pumpAndSettle();

      final setDefaultButton = find.widgetWithText(
        OutlinedButton,
        'Set as Default',
      );
      final resetDefaultButton = find.widgetWithText(
        OutlinedButton,
        'Reset to Default',
      );
      expect(setDefaultButton, findsOneWidget);
      expect(resetDefaultButton, findsOneWidget);

      await widgetTester.ensureVisible(setDefaultButton);
      await widgetTester.tap(setDefaultButton);
      await widgetTester.pumpAndSettle();

      expect(
        WidgetDefaultsStore.hasDefaults(preferences, BooleanBox.widgetType),
        isTrue,
      );

      (containerModel.childModel as BooleanBoxModel).trueColor = Colors.orange;
      (containerModel.childModel as BooleanBoxModel).trueIcon = 'None';

      await widgetTester.ensureVisible(resetDefaultButton);
      await widgetTester.tap(resetDefaultButton);
      await widgetTester.pumpAndSettle();

      final resetModel = containerModel.childModel as BooleanBoxModel;
      expect(resetModel.topic, '/SmartDashboard/Intake');
      expect(resetModel.trueColor.toARGB32(), Colors.purple.toARGB32());
      expect(resetModel.trueIcon, 'Checkmark');

      await WidgetDefaultsStore.clearDefaults(
        preferences,
        BooleanBox.widgetType,
      );
      await widgetTester.ensureVisible(resetDefaultButton);
      await widgetTester.tap(resetDefaultButton);
      await widgetTester.pumpAndSettle();

      final factoryModel = containerModel.childModel as BooleanBoxModel;
      expect(factoryModel.trueColor.toARGB32(), Colors.green.toARGB32());
      expect(factoryModel.trueIcon, 'None');
    },
  );
}
